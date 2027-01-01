import 'dart:async';
import 'dart:math' as math;

import 'package:dsh_remote/dsh_remote.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import '../state/app_state.dart';
import '../state/session_cache.dart';
import '../state/session_usage.dart';
import '../net/haptics.dart';
import '../net/translate.dart';
import '../theme/dsh_theme.dart';
import '../wear/metrics.dart';
import '../wear/round_menu.dart';
import '../wear/round_sheet.dart';
import '../wear/markdown_view.dart';
import '../wear/shape.dart';
import '../wear/shell.dart';
import 'model_page.dart';
import 'permission_page.dart';
import 'prompt_page.dart';
import 'commands_page.dart';
import 'question_page.dart';
import 'workspace_files_page.dart';
import 'session_images.dart';

class SessionPage extends StatefulWidget {
  const SessionPage({super.key, required this.state, required this.sessionId, this.title});

  final AppState state;
  final String sessionId;
  final String? title;

  @override
  State<SessionPage> createState() => _SessionPageState();
}

class _SessionPageState extends State<SessionPage> {
  static const int _pageSize = 200;
  static const int _maxRows = 400;

  final ChatTranscript _transcript = ChatTranscript();
  final ScrollController _scroll = ScrollController();
  /// 乐观回显：已发出、但 Host 的 durable user/message 还没到的消息。
  final List<_PendingPrompt> _pendingPrompts = <_PendingPrompt>[];
  /// 空 transcript 时自动向前翻历史的上限计数，防止异常数据下无限翻页。
  int _emptyAutoLoads = 0;
  /// 用户手动展开过思维链的消息 key：流式结束/State 重建后仍保持展开。
  final Set<String> _userExpandedReasoning = <String>{};
  final List<SessionLogEvent> _cacheEvents = <SessionLogEvent>[];
  final Set<int> _cacheSeqs = <int>{};
  Timer? _saveTimer;

  StreamSubscription<DshEvent>? _sub;
  bool _running = false;
  bool _loading = true;
  bool _historyBusy = false;
  bool _sending = false;
  String? _uploadText;
  String? _failure;
  bool _atBottom = true;
  /// 本页刚改名成功后的标题覆盖（宿主 `session/title` 事件到达或快照刷新后即采用新标题）。
  String? _renamedTitle;
  /// 流式 chunk 的节流渲染定时器（每 50 ms 最多重建一次）。
  Timer? _streamTimer;
  /// 77：流式片段震动的最小间隔（毫秒），避免打满震动队列。
  static const int _hapticGapMs = 45;
  int _lastStreamHapticMs = 0;

  @override
  void initState() {
    super.initState();
    widget.state.addListener(_onStateChanged);
    _scroll.addListener(() {
      if (!_scroll.hasClients) return;
      final ScrollPosition pos = _scroll.position;
      // 倒序列表（reverse: true）：offset 0 就是最新消息所在的位置。
      final bool atBottom = pos.pixels <= 24;
      if (atBottom != _atBottom) setState(() => _atBottom = atBottom);
      // 倒序列表里「最上面（更早）」是 maxScrollExtent；滚到那儿才去要上一页。
      if (pos.maxScrollExtent > 0 &&
          pos.pixels >= pos.maxScrollExtent - 24 &&
          !_historyBusy &&
          !_loading &&
          _transcript.hasMoreHistory) {
        unawaited(_loadOlder(pages: 1));
      }
    });
    _restoreFromCache();
    _open();
  }

  /// 先读本地缓存秒开（同一会话上次看过的消息）。
  void _restoreFromCache() {
    final List<SessionLogEvent> cached = SessionCache.load(widget.sessionId);
    if (cached.isEmpty) return;
    for (final SessionLogEvent e in cached) {
      _transcript.apply(e);
      if (_cacheSeqs.add(e.seq)) _cacheEvents.add(e);
    }
    _loading = false;
    _running = _transcript.running;
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
  }

  void _open() {
    final DshClient? client = widget.state.client;
    if (client == null) {
      setState(() {
        _loading = false;
        _failure = '主机连接已断开';
      });
      return;
    }
    _sub = client.watch(widget.sessionId).listen(
      _onEvent,
      onError: (Object error) {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _failure = '$error';
        });
      },
    );
  }

  void _applyEvent(SessionLogEvent e) {
    _transcript.apply(e);
    if (e is TitleChangedEvent) _renamedTitle = e.title;
    if (_cacheSeqs.add(e.seq)) _cacheEvents.add(e);
    // durable user/message 到了：移除对应 requestId 的乐观回显，避免重复显示。
    if (e is UserMessageEvent) _reconcilePending(event: e);
  }

  static String _normalizeText(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();

  /// 移除已被 durable 消息确认的乐观回显：requestId 精确匹配 → 文本兜底 → 渲染层去重 → 超时清理。
  void _reconcilePending({UserMessageEvent? event}) {
    if (_pendingPrompts.isEmpty) return;
    if (event != null) {
      final String? rid = event.requestId;
      final int before = _pendingPrompts.length;
      if (rid != null) {
        _pendingPrompts.removeWhere((_PendingPrompt p) => p.requestId == rid);
      }
      if (_pendingPrompts.length == before && event.isHumanPrompt) {
        // Host 没回传 rpcId（或与请求不一致）：按文本兜底移除最早一条。
        final String norm = _normalizeText(event.message.text);
        final int idx = _pendingPrompts.indexWhere((_PendingPrompt p) => _normalizeText(p.text) == norm);
        if (idx >= 0) _pendingPrompts.removeAt(idx);
      }
    }
    // 渲染层兜底：requestId 已被 transcript 的 UserChatItem 命中则移除。
    final Set<String> seen = <String>{};
    for (final ChatItem it in _transcript.items) {
      if (it is UserChatItem && it.requestId != null) seen.add(it.requestId!);
    }
    _pendingPrompts.removeWhere((_PendingPrompt p) => seen.contains(p.requestId));
    // 超时清理：30 秒后且 transcript 已有新事件。
    final DateTime now = DateTime.now();
    _pendingPrompts.removeWhere(
      (_PendingPrompt p) => now.difference(p.time) > const Duration(seconds: 30) && _transcript.items.isNotEmpty,
    );
  }

  void _scheduleCacheSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 500), () {
      _cacheEvents.sort((SessionLogEvent a, SessionLogEvent b) => a.seq.compareTo(b.seq));
      if (_cacheEvents.length > SessionCache.maxEvents) {
        _cacheEvents.removeRange(0, _cacheEvents.length - SessionCache.maxEvents);
      }
      SessionCache.save(widget.sessionId, _cacheEvents);
    });
  }

  /// 流式 chunk：事件立即折进 transcript（不退进度），但界面每 50 ms 最多重建一次；
  /// 仍贴底时同时把列表贴回底部。避免逐 chunk 重建整张列表造成的下方抖动。
  void _onStreamEvent(AssistantStreamEvent event) {
    if (!widget.state.streamingEnabled) return;
    _transcript.apply(event);
    _running = _transcript.running;
    _hapticForChunk(event);
    if (_streamTimer != null) return;
    final bool atBottom = _scroll.hasClients ? _scroll.position.pixels <= 24 : _atBottom;
    _streamTimer = Timer(const Duration(milliseconds: 50), () {
      _streamTimer = null;
      if (!mounted) return;
      setState(() {});
      if (atBottom) _scrollToBottom();
    });
  }

  /// 77：正文/思维链的每个流式片段都震一次；相邻两次至少间隔 45 ms。
  void _hapticForChunk(AssistantStreamEvent event) {
    if (event is! AssistantChunkEvent) return;
    final HapticEvent? kind = switch (event.chunk) {
      TextDeltaChunk(:final String text) when text.isNotEmpty => HapticEvent.output,
      ReasoningDeltaChunk(:final String text) when text.isNotEmpty => HapticEvent.reasoning,
      _ => null,
    };
    if (kind == null) return;
    final int now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastStreamHapticMs < _hapticGapMs) return;
    _lastStreamHapticMs = now;
    widget.state.haptic(kind);
  }

  void _onEvent(DshEvent event) {
    if (!mounted) return;
    // 流式 chunk 单独走节流渲染：每个 chunk 都 setState 会让思维链/气泡在底部抖动。
    if (event is AssistantStreamEvent) {
      _onStreamEvent(event);
      return;
    }
    bool firstSnapshot = false;
    bool cacheable = false;
    // 记录更新前的滚动位置：用户不在底部时，新增内容（流式草稿/新消息）后补偿偏移，保持阅读位置。
    final bool hadClients = _scroll.hasClients;
    final double oldPixels = hadClients ? _scroll.position.pixels : 0;
    final double oldMax = hadClients ? _scroll.position.maxScrollExtent : 0;
    final bool wasAtBottom = hadClients ? oldPixels <= 24 : _atBottom;
    setState(() {
      switch (event) {
        case SessionSnapshotEvent(:final List<SessionLogEvent> events, :final SessionProjections projections):
          firstSnapshot = _loading;
          _transcript.projections = projections;
          widget.state.noteSessionProjections(widget.sessionId, projections);
          for (final SessionLogEvent item in events) {
            _applyEvent(item);
          }
          _reconcilePending();
          _transcript.hasMoreHistory = event.hasMore;
          _running = _transcript.running;
          _loading = false;
          cacheable = true;
        case SessionLogEvent():
          _applyEvent(event);
          _running = _transcript.running;
          cacheable = true;
          // 77：工具结果成功/失败各震一次；只对实时到达的事件触发（快照/历史不震）。
          if (event is ToolResultEvent && !event.isSurfaceReplacement) {
            widget.state.haptic(event.isError ? HapticEvent.toolFail : HapticEvent.toolOk);
          }
        case ConnectionStateEvent(:final DshConnectionState state):
          if (state == DshConnectionState.unauthorized) _failure = '登录已失效，请重新登录';
        case _:
          break;
      }
    });
    if (cacheable) _scheduleCacheSave();
    // 第一次拿到快照：直接滚到底。历史不主动全量拉，滚到顶再一页页要。
    if (firstSnapshot) {
      _atBottom = true;
      _scrollToBottom(twice: true);
    } else if (wasAtBottom) {
      _scrollToBottom();
    } else if (hadClients) {
      // 不在底部：底部新增了多少内容，就补偿多少偏移，保持在原来的历史位置。
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scroll.hasClients) return;
        final ScrollPosition pos = _scroll.position;
        final double delta = pos.maxScrollExtent - oldMax;
        if (delta > 0) {
          final double target = (oldPixels + delta).clamp(0.0, pos.maxScrollExtent);
          pos.jumpTo(target);
        }
      });
    }
    _kickAutoLoad();
  }

  /// 往前翻历史：`session/page` 一页页取到取不动为止（默认只取 1 页，按需触发）。
  Future<void> _loadOlder({int pages = 1}) async {
    final DshClient? client = widget.state.client;
    if (client == null || _historyBusy) return;
    if (!_transcript.hasMoreHistory) return;
    int? before = _transcript.oldestSeq;
    // 快照只给了近期窗口（事件为空）：用快照游标取尾部一页，再往前翻。
    final int? tailThrough = before == null ? _transcript.cursor : null;
    if (before == null && (tailThrough == null || tailThrough <= 0)) {
      _transcript.hasMoreHistory = false;
      return;
    }
    _historyBusy = true;
    try {
      for (int i = 0; i < pages; i++) {
        final HistoryPage page = await client.history(
          widget.sessionId,
          throughSeq: before != null ? before - 1 : tailThrough!,
          maxMessages: _pageSize,
        );
        if (page.events.isEmpty) {
          _transcript.hasMoreHistory = false;
          break;
        }
        for (final SessionLogEvent item in page.events) {
          _applyEvent(item);
        }
        _transcript.hasMoreHistory = page.hasMore;
        before = page.events.map((SessionLogEvent e) => e.seq).reduce(math.min);
        if (!page.hasMore) break;
      }
      _scheduleCacheSave();
    } on Object catch (error) {
      _failure = '历史加载失败：$error';
    } finally {
      _historyBusy = false;
      if (mounted) setState(() {});
      _kickAutoLoad();
    }
  }

  /// 内容不足一屏（滚不动）时也自动往前拉一页；滚到顶则由滚动监听触发。
  void _kickAutoLoad() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _loading || _historyBusy || !_transcript.hasMoreHistory) return;
      // 一条消息都没有但还有历史：不能等 ListView 构建（空态时没有 ScrollController 客户端），直接拉。
      if (_transcript.items.isEmpty) {
        if (_emptyAutoLoads >= 6) return;
        _emptyAutoLoads++;
        unawaited(_loadOlder(pages: 1));
        return;
      }
      _emptyAutoLoads = 0;
      if (!_scroll.hasClients) return;
      if (_scroll.position.maxScrollExtent <= 0) {
        unawaited(_loadOlder(pages: 1));
      }
    });
  }

  void _scrollToBottom({bool twice = false}) {
    void jump() {
      if (!_scroll.hasClients) return;
      _scroll.jumpTo(0);
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      jump();
      if (twice) {
        // 多行文本高度变化会让底部再抬一截，补一次。
        Future<void>.delayed(const Duration(milliseconds: 120), () {
          if (mounted) jump();
        });
      }
    });
  }

  /// 排队消息的正文（主机把它放在 message.raw['content'] 的 text 片段里）。
  String _queuedText(Message message) {
    final Object? content = message.raw['content'];
    if (content is List) {
      final StringBuffer buffer = StringBuffer();
      for (final Object? part in content) {
        if (part is Map && part['type'] == 'text' && part['text'] is String) {
          buffer.write(part['text']);
        }
      }
      final String text = buffer.toString().trim();
      if (text.isNotEmpty) return text;
    }
    return '(附件消息)';
  }

  @override
  void dispose() {
    widget.state.removeListener(_onStateChanged);
    _streamTimer?.cancel();
    _saveTimer?.cancel();
    _sub?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  /// 设置变化（如「显示会话图片」开关）时刷新会话页。
  void _onStateChanged() {
    if (mounted) setState(() {});
  }

  /// 从宿主重读一次会话投影（权限档位、模型等），不等 control 帧。
  Future<void> _refreshProjections() async {
    final DshClient? client = widget.state.client;
    if (client == null) return;
    try {
      final SessionProjections? projections = await client.projections(widget.sessionId);
      if (projections != null) {
        _transcript.projections = projections;
        widget.state.noteSessionProjections(widget.sessionId, projections);
      }
    } on Object {
      // 读不到就等宿主 control 帧推送。
    }
  }

  /// 重命名当前会话：成功立即改本地标题，不等宿主 `session/title` 事件。
  Future<void> _rename() async {
    final String current = _renamedTitle ?? _transcript.title ?? widget.title ?? '';
    final String? name = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => TextEditPage(hint: '会话名称', initial: current),
      ),
    );
    if (name == null || !mounted) return;
    final String trimmed = name.trim();
    if (trimmed.isEmpty) {
      await showRoundNotice(context, title: '重命名失败', message: '名称不能为空');
      return;
    }
    if (trimmed == current.trim()) return;
    final String? renamed = await widget.state.renameSession(widget.sessionId, trimmed);
    if (!mounted) return;
    if (renamed == null) {
      await showRoundNotice(context, title: '重命名失败', message: widget.state.freshError ?? '请稍后再试');
      return;
    }
    setState(() => _renamedTitle = renamed);
  }

  /// 归档 / 取消归档当前会话。归档后返回上一页（会话列表）。
  Future<void> _toggleArchive() async {
    final bool archived = widget.state.isArchived(widget.sessionId);
    if (!archived && _running) {
      final bool ok = await showRoundConfirm(
        context,
        title: '会话正在运行',
        message: '归档会停止它正在进行的工作。继续？',
        confirmLabel: '归档',
        danger: true,
      );
      if (!ok || !mounted) return;
    }
    final bool done = archived
        ? await widget.state.unarchiveSession(widget.sessionId)
        : await widget.state.archiveSession(widget.sessionId, stopActivity: _running);
    if (!mounted) return;
    if (!done) {
      await showRoundNotice(
        context,
        title: archived ? '取消归档失败' : '归档失败',
        message: widget.state.freshError ?? '请稍后再试',
      );
      return;
    }
    if (!archived) Navigator.of(context).pop();
  }

  Future<void> _prompt({String? initialMode}) async {
    final PromptDraft? draft = await Navigator.of(context).push<PromptDraft>(
      MaterialPageRoute<PromptDraft>(builder: (_) => PromptPage(running: _running, initialMode: initialMode)),
    );
    if (draft == null) return;
    setState(() {
      _failure = null;
      _sending = true;
      _uploadText = draft.files.isEmpty ? null : '准备上传…';
    });
    // 文件先推到会话工作区，把相对路径写进正文；图片走内联 base64。
    final List<String> paths = <String>[];
    for (final PromptFile file in draft.files) {
      final Stopwatch watch = Stopwatch()..start();
      final String? path = await widget.state.uploadFileToWorkspace(
        widget.sessionId,
        file.bytes,
        file.name,
        onProgress: (int sent, int total) {
          if (!mounted) return;
          final double sec = watch.elapsedMilliseconds / 1000.0;
          final double mb = sent / 1048576.0;
          final double speed = sec > 0.05 ? mb / sec : 0;
          final int pct = total <= 0 ? 0 : (sent * 100 ~/ total);
          setState(() {
            _uploadText = '$pct% · ${mb.toStringAsFixed(1)} MB · ${speed.toStringAsFixed(2)} MB/s';
          });
        },
      );
      watch.stop();
      if (path == null) {
        if (!mounted) return;
        setState(() {
          _sending = false;
          _uploadText = null;
          _failure = widget.state.freshError ?? '文件上传失败';
        });
        return;
      }
      paths.add(path);
    }
    final String text = <String>[
      draft.text,
      if (paths.isNotEmpty) '附件：\n${paths.join('\n')}',
    ].where((String s) => s.trim().isNotEmpty).join('\n\n');
    if (mounted) setState(() => _uploadText = draft.images.isNotEmpty ? '发送图片…' : null);
    final String? requestId = await widget.state.sendPrompt(
      widget.sessionId,
      text,
      mode: draft.mode,
      images: draft.images,
    );
    if (!mounted) return;
    setState(() {
      _sending = false;
      _uploadText = null;
      if (requestId == null) _failure = widget.state.freshError ?? '发送失败';
      if (requestId != null) _pendingPrompts.add(_PendingPrompt(requestId, text, DateTime.now()));
    });
    if (requestId != null) _scrollToBottom();
  }

  Future<void> _openModelPage() async {
    final ModelSelection? current = widget.state.modelOverrideFor(widget.sessionId) ?? _transcript.projections.nextModel;
    final bool? changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => ModelPage(
          state: widget.state,
          sessionId: widget.sessionId,
          current: current,
        ),
      ),
    );
    if (changed == true && mounted) {
      // 79：切换成功后立刻重读一次投影（本地覆盖已由 setSessionModel 写入，不等宿主帧）。
      await _refreshProjections();
      if (!mounted) return;
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool round = WearShape.roundOf(context);
    final ThemeData theme = Theme.of(context);
    final DshColors colors = DshColors.of(context);
    final List<ApprovalRequest> approvals = widget.state.approvalsFor(widget.sessionId);
    final List<UserQuestionRequest> questions = widget.state.questionsFor(widget.sessionId);
    final List<Message> queued = _transcript.projections.queuedMessages;
    final List<ChatItem> all = _transcript.items;
    // 乐观回显的待确认消息（等 durable user/message 到了再移除）。
    final Set<String> confirmedIds = <String>{
      for (final ChatItem it in all)
        if (it is UserChatItem && it.requestId != null) it.requestId!,
    };
    final Set<String> confirmedTexts = <String>{
      for (final ChatItem it in all)
        if (it is UserChatItem) _normalizeText(it.text),
    };
    final List<ChatItem> display = <ChatItem>[
      ...all,
      for (int i = 0; i < _pendingPrompts.length; i++)
        if (!confirmedIds.contains(_pendingPrompts[i].requestId) &&
            !confirmedTexts.contains(_normalizeText(_pendingPrompts[i].text)))
          UserChatItem(
            seq: -1 - i,
            time: _pendingPrompts[i].time,
            text: _pendingPrompts[i].text,
            images: const <ImageAttachment>[],
            files: const <FileAttachment>[],
            requestId: _pendingPrompts[i].requestId,
          ),
    ];
    final List<ChatItem> items = display.length > _maxRows ? display.sublist(display.length - _maxRows) : display;
    // 会话标题可能由主机在首轮之后才写入，优先用流里的最新值。
    final String title = _renamedTitle ?? _transcript.title ?? widget.title ?? '会话';
    final ModelSelection? model = widget.state.modelOverrideFor(widget.sessionId) ?? _transcript.projections.nextModel;
    // 上下文占用：宿主投影里有 contextWindow/pressure 才显示。
    final double? contextFraction = SessionUsage.fromProjections(_transcript.projections).contextFraction;

    return WearPage(
      title: title,
      subtitle: _loading
          ? '正在加载最新对话'
          : (_failure ??
              <String>[
                _running ? '运行中' : '空闲',
                if (model != null) model.model,
              ].join(' · ')),
      subtitleTrailing: contextFraction == null
          ? null
          : _ContextRing(
              fraction: contextFraction,
              round: round,
              onTap: _showContextDetail,
            ),
      leading: IconButton(
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
        iconSize: round ? 15 : 17,
        icon: const Icon(Icons.arrow_back_ios_new),
        onPressed: () => Navigator.of(context).pop(),
      ),
      trailing: <Widget>[
        _TopIconButton(icon: Icons.more_vert, tooltip: '更多', round: round, onTap: _openActions),
      ],
      child: Column(
        children: <Widget>[
          if (approvals.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: _ApprovalCard(
                request: approvals.first,
                onAllow: () => widget.state.respondApproval(approvals.first, allow: true),
                onDeny: () => widget.state.respondApproval(approvals.first, allow: false),
              ),
            ),
          if (questions.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: _QuestionCard(
                request: questions.first,
                round: round,
                theme: theme,
                colors: colors,
                onOpen: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => QuestionPage(state: widget.state, request: questions.first),
                    ),
                  );
                },
                onReject: () => widget.state.rejectQuestion(questions.first),
              ),
            ),
          // 还在排队的消息：随时可以撤回
          for (final Message message in queued)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: _QueuedRow(
                text: _queuedText(message),
                round: round,
                theme: theme,
                colors: colors,
                onWithdraw: () => widget.state.withdrawQueued(widget.sessionId, message.id),
              ),
            ),
          if (_sending)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  SizedBox(
                    width: round ? 12 : 14,
                    height: round ? 12 : 14,
                    child: const CircularProgressIndicator(strokeWidth: 1.6),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      _uploadText == null ? '发送中…' : '上传 $_uploadText',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: round ? 9 : 10, color: colors.textTertiary),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: _loading
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        SizedBox(
                          width: round ? 20 : 24,
                          height: round ? 20 : 24,
                          child: const CircularProgressIndicator(strokeWidth: 2),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '正在加载最新对话',
                          style: TextStyle(fontSize: round ? 9 : 10, color: colors.textTertiary),
                        ),
                      ],
                    ),
                  )
                : Column(
                    children: <Widget>[
                      Expanded(
                        child: items.isEmpty
                            ? Center(
                                child: _transcript.hasMoreHistory
                                    ? Column(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: <Widget>[
                                          SizedBox(
                                            width: round ? 18 : 20,
                                            height: round ? 18 : 20,
                                            child: const CircularProgressIndicator(strokeWidth: 2),
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            '正在加载历史消息…',
                                            style: TextStyle(
                                              fontSize: round ? 9 : 10,
                                              color: colors.textTertiary,
                                            ),
                                          ),
                                        ],
                                      )
                                    : Text(
                                        '这个会话还没有消息。\n点右上角键盘图标发第一条。',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: round ? 10 : 11,
                                          color: colors.textTertiary,
                                          height: 1.4,
                                        ),
                                      ),
                              )
                            : Stack(
                                children: <Widget>[
                                  ListView.builder(
                                    controller: _scroll,
                                    reverse: true,
                                    padding: EdgeInsets.zero,
                                    itemCount: items.length,
                                    // 流式期间列表项会增删/提交：按 key 找回 index，保证 Element/State 按 key 复用，
                                    // 不会因为位置变化把用户展开的思维链重置回折叠。
                                    findChildIndexCallback: (Key key) {
                                      if (key is ValueKey<String>) {
                                        final int pos = items.indexWhere((ChatItem it) => it.key == key.value);
                                        if (pos >= 0) return items.length - 1 - pos;
                                      }
                                      return null;
                                    },
                                    itemBuilder: (BuildContext context, int index) {
                                      final ChatItem chatItem = items[items.length - 1 - index];
                                      return _ChatRow(
                                        // 稳定 key：流式草稿提交为正式消息时保持 State，折叠状态不跳变。
                                        key: ValueKey<String>(chatItem.key),
                                        item: chatItem,
                                        round: round,
                                        theme: theme,
                                        colors: colors,
                                        // 流式中的行不做 AnimatedSize 过渡：每个 chunk 会重定目标导致高度抖动。
                                        animate: widget.state.animationsEnabled &&
                                            !(chatItem is AssistantChatItem && chatItem.streaming),
                                        state: widget.state,
                                        sessionId: widget.sessionId,
                                        showImages: widget.state.showSessionImages,
                                        userExpanded: _userExpandedReasoning.contains(chatItem.key),
                                        onUserToggleReasoning: (bool expanded) {
                                          if (expanded) {
                                            _userExpandedReasoning.add(chatItem.key);
                                          } else {
                                            _userExpandedReasoning.remove(chatItem.key);
                                          }
                                        },
                                      );
                                    },
                                  ),
                                  // 往上翻看历史时，给一个明确的「回到最新」入口。
                                  if (!_atBottom)
                                    Positioned(
                                      right: 0,
                                      bottom: 0,
                                      child: Material(
                                        color: theme.colorScheme.primaryContainer,
                                        shape: const CircleBorder(),
                                        child: InkWell(
                                          customBorder: const CircleBorder(),
                                          onTap: () {
                                            setState(() => _atBottom = true);
                                            _scrollToBottom(twice: true);
                                          },
                                          child: Padding(
                                            padding: const EdgeInsets.all(5),
                                            child: Icon(
                                              Icons.arrow_downward,
                                              size: round ? 14 : 16,
                                              color: theme.colorScheme.onPrimaryContainer,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                      ),
                    ],
                  ),
          ),
          _bottomBar(context, round, theme, colors),
        ],
      ),
    );
  }

  /// 68：底部主操作——空闲时「说点什么…」胶囊；运行中「插话 / 中断」两胶囊。
  Widget _bottomBar(BuildContext context, bool round, ThemeData theme, DshColors colors) {
    if (_running) {
      return Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(
          children: <Widget>[
            Expanded(
              child: _CapsuleButton(
                icon: Icons.keyboard_alt_outlined,
                label: '插话',
                round: round,
                onTap: () => _prompt(initialMode: 'steer'),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: _CapsuleButton(
                icon: Icons.stop_circle_outlined,
                label: '中断',
                round: round,
                danger: true,
                onTap: () => widget.state.cancelTurn(widget.sessionId),
              ),
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: _CapsuleButton(
        icon: Icons.keyboard_alt_outlined,
        label: '说点什么…',
        round: round,
        onTap: () => _prompt(),
      ),
    );
  }

  /// 85：点上下文圆环 → 查看上下文占用 / token 用量详情。
  Future<void> _showContextDetail() async {
    final SessionUsage usage = SessionUsage.fromProjections(_transcript.projections);
    final ThemeData theme = Theme.of(context);
    final DshColors colors = DshColors.of(context);
    String fmt(int n) =>
        n >= 1000000 ? '${(n / 1000000).toStringAsFixed(2)}M' : (n >= 1000 ? '${(n / 1000).toStringAsFixed(1)}k' : '$n');
    final List<List<String>> rows = <List<String>>[
      if (usage.contextFraction != null) <String>['上下文占用', '${(usage.contextFraction! * 100).round()}%'],
      if (usage.contextTokens != null && usage.contextWindow != null)
        <String>['已用 / 窗口', '${fmt(usage.contextTokens!)} / ${fmt(usage.contextWindow!)}'],
      <String>['输入（未缓存）', fmt(usage.uncachedInput)],
      <String>['输出', fmt(usage.output)],
      <String>['缓存读', fmt(usage.cacheRead)],
      <String>['缓存写', fmt(usage.cacheWrite)],
      if (usage.turns != null) <String>['轮次', '${usage.turns}'],
    ];
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (BuildContext sheetContext) => Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHigh,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
          border: Border(top: BorderSide(color: theme.colorScheme.outlineVariant, width: 0.6)),
        ),
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Center(
              child: Container(
                width: 32,
                height: 3.5,
                decoration: BoxDecoration(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text('上下文详情', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: theme.colorScheme.onSurface)),
            const SizedBox(height: 6),
            if (rows.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text('宿主还没有返回上下文投影', textAlign: TextAlign.center, style: TextStyle(fontSize: 10, color: colors.textTertiary)),
              )
            else
              for (final List<String> r in rows)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 2),
                  child: Row(
                    children: <Widget>[
                      Expanded(child: Text(r[0], style: TextStyle(fontSize: 10.5, color: colors.textTertiary))),
                      Text(r[1], style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: theme.colorScheme.onSurface)),
                    ],
                  ),
                ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.center,
              child: TextButton(onPressed: () => Navigator.of(sheetContext).pop(), child: const Text('关闭')),
            ),
          ],
        ),
      ),
    );
  }

  /// 68：⋮ → 圆屏底部操作面板（分组 + 图标 + 当前值）。
  Future<void> _openActions() async {
    final bool pinned = widget.state.isPinned(widget.sessionId);
    final bool archived = widget.state.isArchived(widget.sessionId);
    final String? preset = _transcript.projections.permissionPreset;
    final ModelSelection? model = widget.state.modelOverrideFor(widget.sessionId) ?? _transcript.projections.nextModel;
    final String? picked = await showWearSheet(
      context,
      title: '会话操作',
      subtitle: _renamedTitle ?? _transcript.title ?? widget.title,
      groups: <WearSheetGroup>[
        WearSheetGroup('本会话', <WearSheetItem>[
          const WearSheetItem('重命名', 'rename', icon: Icons.drive_file_rename_outline),
          WearSheetItem(pinned ? '取消置顶' : '置顶', 'pin', icon: pinned ? Icons.push_pin : Icons.push_pin_outlined),
          WearSheetItem(archived ? '取消归档' : '归档', 'archive', icon: Icons.archive_outlined, danger: true),
        ]),
        WearSheetGroup('模型与权限', <WearSheetItem>[
          WearSheetItem('模型与思考强度', 'model', icon: Icons.memory, trailing: model?.model),
          WearSheetItem('权限预设', 'permission', icon: Icons.shield_outlined, trailing: preset),
          const WearSheetItem('工作区文件', 'files', icon: Icons.folder_outlined),
          const WearSheetItem('一键指令', 'commands', icon: Icons.terminal),
        ]),
        WearSheetGroup('控制', <WearSheetItem>[
          if (_running) const WearSheetItem('中断本轮', 'cancel', icon: Icons.stop_circle_outlined, danger: true),
          const WearSheetItem('拉到最新', 'latest', icon: Icons.vertical_align_bottom),
        ]),
      ],
    );
    if (picked == null || !mounted) return;
    if (picked == 'rename') {
      await _rename();
    } else if (picked == 'pin') {
      await widget.state.togglePin(widget.sessionId);
    } else if (picked == 'archive') {
      await _toggleArchive();
    } else if (picked == 'model') {
      await _openModelPage();
    } else if (picked == 'permission') {
      await _openPermissionPage();
    } else if (picked == 'files') {
      await _openWorkspaceFiles();
    } else if (picked == 'commands') {
      _openCommands();
    } else if (picked == 'cancel') {
      await widget.state.cancelTurn(widget.sessionId);
    } else if (picked == 'latest') {
      _scrollToBottom(twice: true);
    }
  }

  Future<void> _openWorkspaceFiles() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => WorkspaceFilesPage(state: widget.state, sessionId: widget.sessionId),
      ),
    );
  }

  Future<void> _openPermissionPage() async {
    final String? preset = _transcript.projections.permissionPreset;
    final bool? changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => PermissionPage(state: widget.state, sessionId: widget.sessionId, current: preset),
      ),
    );
    if (changed == true && mounted) {
      await _refreshProjections();
      setState(() {});
    }
  }

  void _openCommands() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CommandsPage(state: widget.state, sessionId: widget.sessionId),
      ),
    );
  }
}

/// 68：底部胶囊按钮（空闲「说点什么…」/ 运行中「插话」「中断」）。
class _CapsuleButton extends StatelessWidget {
  const _CapsuleButton({
    required this.icon,
    required this.label,
    required this.round,
    required this.onTap,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final bool round;
  final VoidCallback onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DshSurfaces? surfaces = DshSurfaces.maybeOf(context);
    final Color fg = danger ? theme.colorScheme.error : theme.colorScheme.onSurface;
    return Material(
      color: danger ? Colors.transparent : (surfaces?.card.fallbackFill ?? theme.colorScheme.surfaceContainerHigh),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(999),
        side: BorderSide(
          color: danger ? theme.colorScheme.error.withValues(alpha: 0.55) : theme.colorScheme.outlineVariant,
          width: 0.7,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: SizedBox(
          height: round ? 30 : 34,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Icon(icon, size: round ? 13 : 15, color: danger ? theme.colorScheme.error : theme.colorScheme.onSurfaceVariant),
              const SizedBox(width: 4),
              Text(label, style: TextStyle(fontSize: round ? 10.5 : 11.5, fontWeight: FontWeight.w600, color: fg)),
            ],
          ),
        ),
      ),
    );
  }
}

/// 85：副标题旁的可点上下文圆环 + 百分比。
class _ContextRing extends StatelessWidget {
  const _ContextRing({required this.fraction, required this.round, required this.onTap});

  final double fraction;
  final bool round;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DshColors colors = DshColors.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(99),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            SizedBox(
              width: round ? 11 : 13,
              height: round ? 11 : 13,
              child: CircularProgressIndicator(
                value: fraction.clamp(0.0, 1.0),
                strokeWidth: 1.6,
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
              ),
            ),
            const SizedBox(width: 3),
            Text('${(fraction * 100).round()}%', style: TextStyle(fontSize: round ? 9 : 10, color: colors.textTertiary)),
          ],
        ),
      ),
    );
  }
}

/// 85：顶栏的紧凑图标按钮（IconButton 的 tap 目标把标题挤窄了）。
class _TopIconButton extends StatelessWidget {
  const _TopIconButton({required this.icon, required this.tooltip, required this.round, required this.onTap});

  final IconData icon;
  final String tooltip;
  final bool round;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Icon(icon, size: round ? 17 : 19, color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      ),
    );
  }
}

class _ChatRow extends StatefulWidget {
  const _ChatRow({
    super.key,
    required this.item,
    required this.round,
    required this.theme,
    required this.colors,
    required this.state,
    required this.sessionId,
    this.animate = false,
    this.userExpanded = false,
    this.onUserToggleReasoning,
    this.showImages = false,
  });

  final ChatItem item;
  final bool round;
  final ThemeData theme;
  final DshColors colors;
  final AppState state;
  final String sessionId;
  final bool animate;
  /// 设置「显示会话图片」是否开启。
  final bool showImages;
  /// 用户是否手动展开过这条消息的思维链（由父级持久保存，State 重建也不丢）。
  final bool userExpanded;
  final ValueChanged<bool>? onUserToggleReasoning;

  @override
  State<_ChatRow> createState() => _ChatRowState();
}

class _ChatRowState extends State<_ChatRow> {
  bool _expanded = false;
  bool _lastStreaming = false;
  bool _translating = false;
  String? _translated;
  String? _translateError;
  bool _copied = false;
  Timer? _copiedTimer;

  static bool _isStreaming(ChatItem item) => item is AssistantChatItem && item.streaming;

  /// 80：AI 回复里是否含 Markdown 标记（表格 / 标题 / 加粗 / 列表 / 代码等）。
  /// 88：Dart 的 RegExp 不支持 `(?m)` 内联标志（会抛 FormatException: Invalid group → 整行变灰块），
  /// 多行匹配要用 multiLine: true；用 static final 缓存，免得每条消息每次 build 都重编译。
  static final RegExp _mdHeading = RegExp(r'^\s{0,3}#{1,6}\s+\S', multiLine: true);
  static final RegExp _mdBullet = RegExp(r'^\s{0,3}[-*+]\s+\S', multiLine: true);
  static final RegExp _mdNumbered = RegExp(r'^\s{0,3}\d+[.)]\s+\S', multiLine: true);
  static final RegExp _mdQuote = RegExp(r'^\s{0,3}>\s?', multiLine: true);
  static final RegExp _mdTableRow = RegExp(r'^\s*\|.*\|\s*$', multiLine: true);

  static bool _looksLikeMarkdown(String s) {
    if (s.contains('**') || s.contains('__') || s.contains('~~') || s.contains('`')) return true;
    if (_mdHeading.hasMatch(s)) return true;
    if (_mdBullet.hasMatch(s)) return true;
    if (_mdNumbered.hasMatch(s)) return true;
    if (_mdQuote.hasMatch(s)) return true;
    if (s.contains('|---') || _mdTableRow.hasMatch(s)) return true;
    return false;
  }

  @override
  void initState() {
    super.initState();
    _lastStreaming = _isStreaming(widget.item);
    // 流式输出期间默认展开，实时显示思维链；用户手动展开过的保持展开。
    _expanded = _lastStreaming || widget.userExpanded;
  }

  @override
  void didUpdateWidget(covariant _ChatRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    final bool now = _isStreaming(widget.item);
    if (now && !_lastStreaming) {
      // 新一轮流式开始：默认展开。
      _expanded = true;
    } else if (!now && _lastStreaming) {
      // 流式输出结束：思维链自动折叠；用户手动展开过的保持展开。
      _expanded = widget.userExpanded;
    } else if (!now) {
      // 非流式期间以父级记录的「用户手动展开」为准（State 被复用/重建后保持一致）。
      _expanded = widget.userExpanded;
    }
    _lastStreaming = now;
  }

  /// 一键复制这条回复的全部正文（只对已完成的 AI 回复显示）。
  Future<void> _copyAll(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    setState(() => _copied = true);
    _copiedTimer?.cancel();
    _copiedTimer = Timer(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  void dispose() {
    _copiedTimer?.cancel();
    super.dispose();
  }

  Future<void> _translate(String text) async {
    setState(() {
      _translating = true;
      _translateError = null;
    });
    try {
      final String result = await TranscriptTranslate.toZh(text);
      if (!mounted) return;
      setState(() {
        _translating = false;
        _translated = result;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _translating = false;
        _translateError = '翻译失败：$error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool round = widget.round;
    final ThemeData theme = widget.theme;
    final DshColors colors = widget.colors;
    final (String who, String text, String reasoning, bool mine, bool streaming) = switch (widget.item) {
      UserChatItem(:final String text) => ('你', text, '', true, false),
      AssistantChatItem(:final String text, :final String reasoning, :final bool streaming) =>
        ('DSH', text.trim().isEmpty ? (streaming ? '' : '…') : text, reasoning.trim(), false, streaming),
      ToolChatItem(:final String name, :final ToolStatus status) => ('工具', '$name · ${_statusText(status)}', '', false, false),
      NoticeChatItem(:final String text, :final String kind) => (kind, text, '', false, false),
    };
    if (text.isEmpty && reasoning.isEmpty) return const SizedBox.shrink();
    // AI 阅读到的图片（工具结果里的 ImagePart）+ 用户消息里的图片。
    final List<ImageAttachment> images = <ImageAttachment>[
      if (widget.item case final ToolChatItem tool)
        for (final Part p in tool.resultParts)
          if (p is ImagePart) p.attachment,
      if (widget.item case final UserChatItem user) ...user.images,
    ];
    final Widget body = Padding(
      padding: EdgeInsets.only(bottom: WearMetrics.s(4)),
      child: Column(
        crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            who,
            style: TextStyle(
              fontSize: round ? 8.5 : 9.5,
              color: colors.textDisabled,
              decoration: TextDecoration.none,
            ),
          ),
          if (reasoning.isNotEmpty) _reasoningBlock(reasoning),
          if (text.isNotEmpty)
            Container(
              width: double.infinity,
              padding: EdgeInsets.symmetric(horizontal: round ? 8 : 9, vertical: round ? 5 : 6),
              decoration: BoxDecoration(
                color: mine
                    ? (DshSurfaces.maybeOf(context)?.userBubble ?? theme.colorScheme.primaryContainer)
                    : (DshSurfaces.maybeOf(context)?.card.fallbackFill ?? theme.colorScheme.surfaceContainerHigh),
                borderRadius: BorderRadius.circular(round ? 12 : 10),
              ),
              child: (!mine && _looksLikeMarkdown(text))
                  ? MarkdownView(source: text, round: round)
                  : Text(
                      text,
                      style: TextStyle(
                        fontSize: round ? 10 : 11,
                        height: 1.35,
                        decoration: TextDecoration.none,
                        color: mine
                            ? (DshSurfaces.maybeOf(context)?.onUserBubble ?? theme.colorScheme.onPrimaryContainer)
                            : theme.colorScheme.onSurface,
                      ),
                    ),
            ),
          // 回复完成后，气泡左下角给一个「复制」按钮：一键复制全部正文。
          if (!mine && !streaming && text.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: InkWell(
                onTap: () => _copyAll(text),
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(
                        _copied ? Icons.check : Icons.copy_all_outlined,
                        size: round ? 10 : 11,
                        color: _copied ? theme.colorScheme.primary : colors.textTertiary,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        _copied ? '已复制' : '复制',
                        style: TextStyle(
                          fontSize: round ? 8.5 : 9,
                          color: _copied ? theme.colorScheme.primary : colors.textTertiary,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (widget.showImages && images.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: SessionImages(
                state: widget.state,
                sessionId: widget.sessionId,
                images: images,
                round: round,
                theme: theme,
                colors: colors,
              ),
            ),
        ],
      ),
    );
    // 界面动画开启时，消息增高（流式输出）与折叠用短过渡。
    return widget.animate
        ? AnimatedSize(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            alignment: Alignment.topCenter,
            child: body,
          )
        : body;
  }

  /// 思维链：默认折叠成一行，点开才看内容；展开后可一键翻译成中文。
  Widget _reasoningBlock(String reasoning) {
    final bool round = widget.round;
    final ThemeData theme = widget.theme;
    final DshColors colors = widget.colors;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 3),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(round ? 10 : 8),
        border: Border.all(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6), width: 0.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          InkWell(
            onTap: () {
              final bool next = !_expanded;
              setState(() => _expanded = next);
              widget.onUserToggleReasoning?.call(next);
            },
            borderRadius: BorderRadius.circular(round ? 10 : 8),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: round ? 7 : 8, vertical: round ? 4 : 5),
              child: Row(
                children: <Widget>[
                  Icon(Icons.psychology_outlined, size: round ? 10 : 11, color: colors.textTertiary),
                  const SizedBox(width: 3),
                  Text(
                    '深度思考',
                    style: TextStyle(
                      fontSize: round ? 8.5 : 9,
                      color: colors.textTertiary,
                      decoration: TextDecoration.none,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      _lastStreaming
                          ? '生成中…'
                          : (_expanded ? '' : '${reasoning.length} 字 · 点开'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: round ? 8 : 8.5,
                        color: colors.textDisabled,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                  Icon(_expanded ? Icons.expand_less : Icons.expand_more, size: round ? 12 : 13, color: colors.textTertiary),
                ],
              ),
            ),
          ),
          if (_expanded)
            Padding(
              padding: EdgeInsets.fromLTRB(round ? 7 : 8, 0, round ? 7 : 8, round ? 5 : 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    reasoning,
                    style: TextStyle(
                      fontSize: round ? 9 : 9.5,
                      height: 1.3,
                      color: colors.textTertiary,
                      decoration: TextDecoration.none,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: <Widget>[
                      InkWell(
                        onTap: _translating || _translated != null ? null : () => _translate(reasoning),
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: theme.colorScheme.primary.withValues(alpha: 0.5), width: 0.6),
                          ),
                          child: Text(
                            _translating ? '翻译中…' : (_translated != null ? '已翻译' : '翻译成中文'),
                            style: TextStyle(
                              fontSize: round ? 8.5 : 9,
                              color: theme.colorScheme.primary,
                              fontWeight: FontWeight.w600,
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (_translated != null) ...<Widget>[
                    const SizedBox(height: 3),
                    Container(
                      width: double.infinity,
                      padding: EdgeInsets.symmetric(horizontal: round ? 6 : 7, vertical: round ? 4 : 5),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primaryContainer.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        _translated!,
                        style: TextStyle(
                          fontSize: round ? 9 : 9.5,
                          height: 1.3,
                          color: theme.colorScheme.onSurface,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                  ],
                  if (_translateError != null) ...<Widget>[
                    const SizedBox(height: 2),
                    Text(
                      _translateError!,
                      style: TextStyle(fontSize: 8, color: theme.colorScheme.error, decoration: TextDecoration.none),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  static String _statusText(ToolStatus status) => switch (status) {
        ToolStatus.streaming => '准备中',
        ToolStatus.running => '运行中',
        ToolStatus.awaitingApproval => '等审批',
        ToolStatus.succeeded => '完成',
        ToolStatus.failed => '失败',
        ToolStatus.denied => '被拒',
        ToolStatus.cancelled => '已取消',
      };
}

/// 提问卡：ask_user_question 工具发来的问题，点选项即作答，也可自定义回答或拒绝。
class _QuestionCard extends StatelessWidget {
  const _QuestionCard({
    required this.request,
    required this.round,
    required this.theme,
    required this.colors,
    required this.onOpen,
    required this.onReject,
  });

  final UserQuestionRequest request;
  final bool round;
  final ThemeData theme;
  final DshColors colors;
  final VoidCallback onOpen;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final List<UserQuestion> qs = request.questions;
    if (qs.isEmpty) return const SizedBox.shrink();
    final int optionCount = qs.fold(0, (int n, UserQuestion q) => n + q.options.length);
    // 圆屏上只占一行：题目全文点「作答」进作答页看，按钮始终留在可见区域内（V26 修 75）。
    final String label = 'AI 提问 · ${qs.length} 题${optionCount > 0 ? ' · $optionCount 选项' : ''}';
    return Container(
      padding: EdgeInsets.symmetric(horizontal: round ? 8 : 10, vertical: round ? 4 : 5),
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(round ? 14 : 10),
        border: Border.all(color: theme.colorScheme.primary.withValues(alpha: 0.5), width: 0.7),
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.help_outline, size: round ? 11 : 12, color: theme.colorScheme.primary),
          const SizedBox(width: 4),
          Expanded(
            child: InkWell(
              onTap: onOpen,
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: round ? 9.5 : 10.5,
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.onSurface,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          _Pill(label: '作答', color: theme.colorScheme.primary, onTap: onOpen),
          const SizedBox(width: 4),
          _Pill(label: '拒绝', color: theme.colorScheme.error, onTap: onReject),
        ],
      ),
    );
  }
}

class _ApprovalCard extends StatelessWidget {
  const _ApprovalCard({required this.request, required this.onAllow, required this.onDeny});

  final ApprovalRequest request;
  final VoidCallback onAllow;
  final VoidCallback onDeny;

  @override
  Widget build(BuildContext context) {
    final bool round = WearShape.roundOf(context);
    final ThemeData theme = Theme.of(context);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: round ? 8 : 10, vertical: round ? 5 : 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(round ? 14 : 10),
        border: Border.all(color: theme.colorScheme.error.withValues(alpha: 0.45), width: 0.7),
      ),
      // 描述区限高可滚，按钮单独一行固定在卡片底部：长描述不会再把握手/拒绝挤出圆屏（V26 修 75）。
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 46),
            child: SingleChildScrollView(
              child: Text(
                request.describe('zh'),
                style: TextStyle(fontSize: round ? 9.5 : 10.5, height: 1.35, color: theme.colorScheme.onSurface),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: <Widget>[
              _Pill(label: '允许', color: theme.colorScheme.primary, onTap: onAllow),
              const SizedBox(width: 4),
              _Pill(label: '拒绝', color: theme.colorScheme.error, onTap: onDeny),
            ],
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.color, required this.onTap});

  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: 0.6), width: 0.7),
        ),
        child: Text(label, style: TextStyle(fontSize: 9.5, color: color, fontWeight: FontWeight.w600)),
      ),
    );
  }
}

/// 一条还在排队的消息：显示正文片段 + 撤回。
class _QueuedRow extends StatelessWidget {
  const _QueuedRow({
    required this.text,
    required this.round,
    required this.theme,
    required this.colors,
    required this.onWithdraw,
  });

  final String text;
  final bool round;
  final ThemeData theme;
  final DshColors colors;
  final VoidCallback onWithdraw;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: round ? 8 : 9, vertical: round ? 4 : 5),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(round ? 12 : 10),
        border: Border.all(color: theme.colorScheme.outlineVariant, width: 0.6),
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.schedule, size: round ? 11 : 12, color: colors.textTertiary),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: round ? 9 : 10,
                color: theme.colorScheme.onSurface,
                decoration: TextDecoration.none,
              ),
            ),
          ),
          InkWell(
            onTap: onWithdraw,
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              child: Text(
                '撤回',
                style: TextStyle(
                  fontSize: round ? 8.5 : 9.5,
                  color: theme.colorScheme.error,
                  decoration: TextDecoration.none,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}


/// 乐观回显的待确认消息（requestId 与 user/message.source.rpcId 对应）。
class _PendingPrompt {
  _PendingPrompt(this.requestId, this.text, this.time);

  final String requestId;
  final String text;
  final DateTime time;
}
