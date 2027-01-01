import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dsh_remote/dsh_remote.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import '../state/app_state.dart';
import '../theme/dsh_theme.dart';
import '../wear/file_kind.dart';
import '../wear/markdown_view.dart';
import '../wear/shape.dart';
import '../wear/shell.dart';
import 'workspace_download.dart';

/// 工作区文件：列目录 → 按后缀显示图标 → 可打开的类型查看 → 下载到手表公共下载目录。
class WorkspaceFilesPage extends StatefulWidget {
  const WorkspaceFilesPage({super.key, required this.state, required this.sessionId, this.path = ''});

  final AppState state;
  final String sessionId;
  final String path;

  @override
  State<WorkspaceFilesPage> createState() => _WorkspaceFilesPageState();
}

class _DirCacheEntry {
  const _DirCacheEntry(this.entries, this.at, this.truncated);

  final List<DshWorkspaceEntry> entries;
  final DateTime at;
  final bool truncated;
}

class _WorkspaceFilesPageState extends State<WorkspaceFilesPage> {
  /// 目录列表缓存：同一会话同一目录 30 秒内直接用，返回父目录不再重拉。
  static final Map<String, _DirCacheEntry> _cache = <String, _DirCacheEntry>{};
  static const Duration _cacheTtl = Duration(seconds: 30);

  List<DshWorkspaceEntry> _entries = <DshWorkspaceEntry>[];
  String? _error;
  bool _loading = true;
  bool _refreshing = false;
  bool _truncated = false;

  String get _cacheKey => '${widget.sessionId}::${widget.path}';

  @override
  void initState() {
    super.initState();
    final _DirCacheEntry? cached = _cache[_cacheKey];
    if (cached != null) {
      _entries = cached.entries;
      _truncated = cached.truncated;
      _loading = false;
    }
    _load();
  }

  Future<void> _load({bool force = false}) async {
    final DshClient? client = widget.state.client;
    if (client == null) {
      setState(() {
        _loading = false;
        _error = '连接已断开';
      });
      return;
    }
    final _DirCacheEntry? cached = _cache[_cacheKey];
    if (cached != null && !force && DateTime.now().difference(cached.at) < _cacheTtl) {
      if (mounted) {
        setState(() {
          _entries = cached.entries;
          _truncated = cached.truncated;
          _loading = false;
          _refreshing = false;
        });
      }
      return;
    }
    if (mounted) setState(() => _refreshing = true);
    try {
      final DshWorkspaceListing listing = await client.listWorkspace(widget.sessionId, widget.path);
      final List<DshWorkspaceEntry> sorted = listing.entries.toList()
        ..sort((DshWorkspaceEntry a, DshWorkspaceEntry b) {
          if (a.isDirectory != b.isDirectory) return a.isDirectory ? -1 : 1;
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
        });
      _cache[_cacheKey] = _DirCacheEntry(sorted, DateTime.now(), listing.truncated);
      if (!mounted) return;
      setState(() {
        _entries = sorted;
        _truncated = listing.truncated;
        _loading = false;
        _refreshing = false;
        _error = null;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _refreshing = false;
        _error = '$error';
      });
    }
  }

  String _join(String name) => widget.path.isEmpty ? name : '${widget.path}/$name';

  @override
  Widget build(BuildContext context) {
    final bool round = WearShape.roundOf(context);
    final ThemeData theme = Theme.of(context);
    final DshColors colors = DshColors.of(context);
    final List<DshWorkspaceEntry> entries = _entries;
    final String countText = _loading
        ? ''
        : (_entries.isEmpty ? '' : ' · ${entries.length} 条${_truncated ? '+' : ''}');

    return WearPage(
      title: '工作区文件',
      subtitle: '${widget.path.isEmpty ? '根目录' : widget.path}$countText${_refreshing ? ' · 刷新中' : ''}',
      leading: IconButton(
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
        iconSize: round ? 15 : 17,
        icon: const Icon(Icons.arrow_back_ios_new),
        onPressed: () => Navigator.of(context).pop(),
      ),
      trailing: <Widget>[
        IconButton(
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
          iconSize: round ? 15 : 17,
          icon: const Icon(Icons.refresh),
          onPressed: _refreshing ? null : () => _load(force: true),
        ),
      ],
      child: _loading
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                  const SizedBox(height: 6),
                  Text('读取目录中…', style: TextStyle(fontSize: round ? 9 : 10, color: colors.textTertiary)),
                ],
              ),
            )
          : _error != null && entries.isEmpty
              ? Center(
                  child: Text(
                    '$_error\n\n点右上角刷新重试',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: round ? 9 : 10, color: theme.colorScheme.error),
                  ),
                )
              : entries.isEmpty
                  ? Center(
                      child: Text(
                        '这个目录是空的。',
                        style: TextStyle(fontSize: round ? 10 : 11, color: colors.textTertiary),
                      ),
                    )
                  : Column(
                      children: <Widget>[
                        if (_error != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              _error!,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 8.5, color: theme.colorScheme.error),
                            ),
                          ),
                        Expanded(
                          child: ListView.separated(
                            padding: EdgeInsets.zero,
                            itemCount: entries.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 5),
                            itemBuilder: (BuildContext context, int index) {
                              final DshWorkspaceEntry e = entries[index];
                              final String full = _join(e.name);
                              final WorkspaceFileType type = detectWorkspaceFile(e.name);
                              return WearTile(
                                icon: e.isDirectory ? Icons.folder_outlined : type.icon,
                                title: e.name,
                                subtitle: e.isDirectory ? '目录' : '${type.label} · ${formatBytes(e.size)}',
                                trailingText: e.isDirectory ? null : (type.openable ? '查看' : '详情'),
                                onTap: () {
                                  if (e.isDirectory) {
                                    Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) => WorkspaceFilesPage(
                                          state: widget.state,
                                          sessionId: widget.sessionId,
                                          path: full,
                                        ),
                                      ),
                                    );
                                  } else if (type.isImage) {
                                    Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) => _WorkspaceImagePage(
                                          state: widget.state,
                                          sessionId: widget.sessionId,
                                          path: full,
                                          name: e.name,
                                          size: e.size,
                                        ),
                                      ),
                                    );
                                  } else if (type.isText) {
                                    Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) => _WorkspaceTextPage(
                                          state: widget.state,
                                          sessionId: widget.sessionId,
                                          path: full,
                                          name: e.name,
                                          size: e.size,
                                        ),
                                      ),
                                    );
                                  } else {
                                    Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) => _WorkspaceFileInfoPage(
                                          state: widget.state,
                                          sessionId: widget.sessionId,
                                          path: full,
                                          name: e.name,
                                          size: e.size,
                                        ),
                                      ),
                                    );
                                  }
                                },
                              );
                            },
                          ),
                        ),
                      ],
                    ),
    );
  }
}

/// 下载进度面板：下载中显示进度条 + 百分比 + 已下载/总大小 + 停止；结束后显示保存路径或错误。
class _DownloadPanel extends StatelessWidget {
  const _DownloadPanel({
    required this.task,
    required this.round,
    required this.theme,
    required this.colors,
    required this.onCancel,
  });

  final WorkspaceDownloadTask? task;
  final bool round;
  final ThemeData theme;
  final DshColors colors;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final WorkspaceDownloadTask? t = task;
    if (t == null) return const SizedBox.shrink();
    final double textSize = round ? 8.5 : 9;
    if (t.running) {
      final int? total = t.totalBytes;
      final String pct = (total != null && total > 0) ? '${((t.downloaded * 100) ~/ total).clamp(0, 100)}% · ' : '';
      return Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(value: t.progress, minHeight: 4),
            ),
            const SizedBox(height: 2),
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    '下载中 $pct${formatBytes(t.downloaded)}${total != null ? ' / ${formatBytes(total)}' : ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: textSize, color: colors.textTertiary, decoration: TextDecoration.none),
                  ),
                ),
                InkWell(
                  onTap: onCancel,
                  borderRadius: BorderRadius.circular(10),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                    child: Text(
                      '停止',
                      style: TextStyle(
                        fontSize: textSize,
                        color: theme.colorScheme.error,
                        fontWeight: FontWeight.w600,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }
    if (t.cancelled) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text('已停止下载', style: TextStyle(fontSize: textSize, color: colors.textTertiary, decoration: TextDecoration.none)),
      );
    }
    if (t.error != null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text(
          '下载失败：${t.error}',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: textSize, color: theme.colorScheme.error, decoration: TextDecoration.none),
        ),
      );
    }
    if (t.savedPath != null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text('已保存：${t.savedPath}', style: TextStyle(fontSize: textSize, color: colors.textTertiary, decoration: TextDecoration.none)),
      );
    }
    return const SizedBox.shrink();
  }
}

/// 顶部下载/停止按钮。
Widget _downloadAction({
  required bool round,
  required WorkspaceDownloadTask? task,
  required VoidCallback onStart,
}) {
  final bool running = task?.running ?? false;
  return IconButton(
    visualDensity: VisualDensity.compact,
    padding: EdgeInsets.zero,
    constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
    iconSize: round ? 15 : 17,
    icon: Icon(running ? Icons.stop_circle_outlined : Icons.download_outlined),
    tooltip: running ? '停止下载' : '下载到手表',
    onPressed: running ? () => task?.cancel() : onStart,
  );
}

/// 文本文件只读查看（滚动到底自动加载下一页）+ 流式下载（进度/停止）。
class _WorkspaceTextPage extends StatefulWidget {
  const _WorkspaceTextPage({
    required this.state,
    required this.sessionId,
    required this.path,
    required this.name,
    this.size,
  });

  final AppState state;
  final String sessionId;
  final String path;
  final String name;
  final int? size;

  @override
  State<_WorkspaceTextPage> createState() => _WorkspaceTextPageState();
}

class _WorkspaceTextPageState extends State<_WorkspaceTextPage> {
  static const int _limit = 200;
  final StringBuffer _buffer = StringBuffer();
  final ScrollController _scroll = ScrollController();
  int _nextOffset = 1;
  bool _eof = false;
  bool _busy = false;
  String? _error;
  bool _copied = false;
  Timer? _copiedTimer;
  /// 78：Markdown / CSV / TSV 默认用渲染视图，可切回原文（复制局部源码用）。
  bool _rendered = true;
  WorkspaceDownloadTask? get _task => widget.state.downloadManager.taskFor(widget.sessionId, widget.path);

  /// 可渲染的类型：markdown / csv / tsv；其他文本只有原文视图。
  String get _renderKind {
    final String lower = widget.name.toLowerCase();
    if (lower.endsWith('.md') || lower.endsWith('.markdown') || lower.endsWith('.mdx')) return 'markdown';
    if (lower.endsWith('.csv')) return 'csv';
    if (lower.endsWith('.tsv')) return 'tsv';
    return '';
  }

  bool get _canRender => _renderKind.isNotEmpty;
  bool get _showRendered => _canRender && _rendered;

  @override
  void initState() {
    super.initState();
    widget.state.downloadManager.addListener(_onDownloadManager);
    _scroll.addListener(() {
      if (!_scroll.hasClients) return;
      final ScrollPosition pos = _scroll.position;
      if (pos.maxScrollExtent > 0 && pos.pixels >= pos.maxScrollExtent - 60 && !_busy && !_eof) {
        _more();
      }
    });
    _more();
  }

  @override
  void dispose() {
    _copiedTimer?.cancel();
    widget.state.downloadManager.removeListener(_onDownloadManager);
    _scroll.dispose();
    super.dispose();
  }

  /// 复制当前已加载的全部文本内容。
  Future<void> _copyAll() async {
    final String text = _buffer.toString();
    if (text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    setState(() => _copied = true);
    _copiedTimer?.cancel();
    _copiedTimer = Timer(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  void _onDownloadManager() {
    if (mounted) setState(() {});
  }

  Future<void> _more() async {
    final DshClient? client = widget.state.client;
    if (client == null || _busy || _eof) return;
    setState(() => _busy = true);
    try {
      final DshWorkspaceText page =
          await client.readWorkspaceText(widget.sessionId, widget.path, offset: _nextOffset, limit: _limit);
      if (!mounted) return;
      setState(() {
        _buffer.write(page.text);
        if (!page.eof) _buffer.write('\n');
        _nextOffset = page.offset + page.lines;
        _eof = page.eof;
        _busy = false;
        _error = null;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = '$error';
      });
    }
  }

  void _startDownload() {
    final DshClient? client = widget.state.client;
    if (client == null) {
      setState(() => _error = '连接已断开');
      return;
    }
    if (_task?.running == true) return;
    widget.state.downloadManager.start(
      client: client,
      sessionId: widget.sessionId,
      path: widget.path,
      name: widget.name,
      kind: WorkspaceDownloadKind.text,
      hintTotalBytes: widget.size,
    );
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final bool round = WearShape.roundOf(context);
    final ThemeData theme = Theme.of(context);
    final DshColors colors = DshColors.of(context);
    final String text = _buffer.toString();
    final bool downloading = _task?.running ?? false;
    return WearPage(
      title: widget.name,
      subtitle: downloading
          ? '下载中'
          : (_eof ? '已读完 · ${text.length} 字符' : '已读 ${text.length} 字符 · 滚动继续'),
      leading: IconButton(
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
        iconSize: round ? 15 : 17,
        icon: const Icon(Icons.arrow_back_ios_new),
        onPressed: () => Navigator.of(context).pop(),
      ),
      trailing: <Widget>[
        if (_canRender)
          IconButton(
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
            iconSize: round ? 15 : 17,
            icon: Icon(_showRendered ? Icons.text_snippet_outlined : Icons.article_outlined),
            tooltip: _showRendered ? '看原文' : '渲染显示',
            onPressed: () => setState(() => _rendered = !_rendered),
          ),
        IconButton(
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
          iconSize: round ? 15 : 17,
          icon: Icon(_copied ? Icons.check : Icons.copy_all_outlined),
          tooltip: '复制全文',
          onPressed: _copyAll,
        ),
        _downloadAction(round: round, task: _task, onStart: _startDownload),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _DownloadPanel(task: _task, round: round, theme: theme, colors: colors, onCancel: () => widget.state.downloadManager.cancel(widget.sessionId, widget.path)),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(_error!, style: TextStyle(fontSize: 8.5, color: theme.colorScheme.error)),
            ),
          Expanded(
            child: SingleChildScrollView(
              controller: _scroll,
              child: _showRendered
                  ? _buildRendered(text, round, theme, colors)
                  : SelectableText(
                      text.isEmpty ? (_busy ? '读取中…' : '（空文件）') : text,
                      style: TextStyle(
                        fontSize: round ? 8 : 9,
                        height: 1.3,
                        fontFamily: 'monospace',
                        color: theme.colorScheme.onSurface,
                        decoration: TextDecoration.none,
                      ),
                    ),
            ),
          ),
          if (_busy && !_eof)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text('加载更多…', textAlign: TextAlign.center, style: TextStyle(fontSize: 8.5, color: colors.textTertiary)),
            ),
        ],
      ),
    );
  }

  /// 78：渲染视图（Markdown 标题/列表/代码块/表格；CSV/TSV 表格）。
  Widget _buildRendered(String text, bool round, ThemeData theme, DshColors colors) {
    final double small = round ? 8.5 : 9.5;
    if (text.trim().isEmpty) {
      return Text(
        _busy ? '读取中…' : '（空文件）',
        style: TextStyle(fontSize: small, color: colors.textTertiary, decoration: TextDecoration.none),
      );
    }
    if (_renderKind == 'markdown') {
      return MarkdownView(source: text, round: round);
    }
    final List<List<String>> rows = parseDelimited(text, _renderKind == 'tsv' ? '\t' : ',');
    if (rows.isEmpty) {
      return Text('（空文件）', style: TextStyle(fontSize: small, color: colors.textTertiary, decoration: TextDecoration.none));
    }
    final List<String> header = rows.first;
    final List<List<String>> body = rows.length > 1 ? rows.sublist(1) : const <List<String>>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(bottom: 3),
          child: Text(
            '表格 · ${rows.length} 行 × ${header.length} 列',
            style: TextStyle(fontSize: small, color: colors.textTertiary, decoration: TextDecoration.none),
          ),
        ),
        MdTableView(header: header, rows: body, round: round),
        const SizedBox(height: 8),
      ],
    );
  }
}

/// 图片查看：显示首个字节窗口，下载则按窗口流式拉取完整文件。
class _WorkspaceImagePage extends StatefulWidget {
  const _WorkspaceImagePage({
    required this.state,
    required this.sessionId,
    required this.path,
    required this.name,
    this.size,
  });

  final AppState state;
  final String sessionId;
  final String path;
  final String name;
  final int? size;

  @override
  State<_WorkspaceImagePage> createState() => _WorkspaceImagePageState();
}

class _WorkspaceImagePageState extends State<_WorkspaceImagePage> {
  Uint8List? _bytes;
  String? _error;
  bool _loading = true;
  WorkspaceDownloadTask? get _task => widget.state.downloadManager.taskFor(widget.sessionId, widget.path);

  @override
  void initState() {
    super.initState();
    widget.state.downloadManager.addListener(_onDownloadManager);
    _load();
  }

  @override
  void dispose() {
    widget.state.downloadManager.removeListener(_onDownloadManager);
    super.dispose();
  }

  void _onDownloadManager() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    final DshClient? client = widget.state.client;
    if (client == null) {
      setState(() {
        _loading = false;
        _error = '连接已断开';
      });
      return;
    }
    try {
      final int length = (widget.size ?? 1024).clamp(1, 2 * 1024 * 1024);
      final DshWorkspaceBytes window =
          await client.readWorkspaceWindow(widget.sessionId, widget.path, offset: 0, length: length);
      if (!mounted) return;
      setState(() {
        _bytes = window.data;
        _loading = false;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$error';
      });
    }
  }

  void _startDownload() {
    final DshClient? client = widget.state.client;
    if (client == null) {
      setState(() => _error = '连接已断开');
      return;
    }
    if (_task?.running == true) return;
    widget.state.downloadManager.start(
      client: client,
      sessionId: widget.sessionId,
      path: widget.path,
      name: widget.name,
      kind: WorkspaceDownloadKind.binary,
      hintTotalBytes: widget.size,
    );
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final bool round = WearShape.roundOf(context);
    final DshColors colors = DshColors.of(context);
    final ThemeData theme = Theme.of(context);
    return WearPage(
      title: widget.name,
      subtitle: (_task?.running ?? false) ? '下载中' : '图片',
      leading: IconButton(
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
        iconSize: round ? 15 : 17,
        icon: const Icon(Icons.arrow_back_ios_new),
        onPressed: () => Navigator.of(context).pop(),
      ),
      trailing: <Widget>[
        _downloadAction(round: round, task: _task, onStart: _startDownload),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _DownloadPanel(task: _task, round: round, theme: theme, colors: colors, onCancel: () => widget.state.downloadManager.cancel(widget.sessionId, widget.path)),
          Expanded(
            child: _loading
                ? const Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)))
                : _error != null
                    ? Center(child: Text(_error!, style: TextStyle(fontSize: 9, color: theme.colorScheme.error)))
                    : Center(
                        child: _bytes == null
                            ? Text('没有数据', style: TextStyle(fontSize: 10, color: colors.textTertiary))
                            : ClipRRect(
                                borderRadius: BorderRadius.circular(round ? 16 : 10),
                                child: Image.memory(_bytes!, fit: BoxFit.contain),
                              ),
                      ),
          ),
        ],
      ),
    );
  }
}

/// 不可在手表上打开的格式（apk / exe / zip / pdf / 音视频 / 文档等）：只显示文件信息 + 下载。
class _WorkspaceFileInfoPage extends StatefulWidget {
  const _WorkspaceFileInfoPage({
    required this.state,
    required this.sessionId,
    required this.path,
    required this.name,
    this.size,
  });

  final AppState state;
  final String sessionId;
  final String path;
  final String name;
  final int? size;

  @override
  State<_WorkspaceFileInfoPage> createState() => _WorkspaceFileInfoPageState();
}

class _WorkspaceFileInfoPageState extends State<_WorkspaceFileInfoPage> {
  WorkspaceDownloadTask? get _task => widget.state.downloadManager.taskFor(widget.sessionId, widget.path);

  @override
  void initState() {
    super.initState();
    widget.state.downloadManager.addListener(_onDownloadManager);
  }

  @override
  void dispose() {
    widget.state.downloadManager.removeListener(_onDownloadManager);
    super.dispose();
  }

  void _onDownloadManager() {
    if (mounted) setState(() {});
  }

  void _startDownload() {
    final DshClient? client = widget.state.client;
    if (client == null) {
      setState(() {});
      return;
    }
    if (_task?.running == true) return;
    widget.state.downloadManager.start(
      client: client,
      sessionId: widget.sessionId,
      path: widget.path,
      name: widget.name,
      kind: WorkspaceDownloadKind.binary,
      hintTotalBytes: widget.size,
    );
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final bool round = WearShape.roundOf(context);
    final ThemeData theme = Theme.of(context);
    final DshColors colors = DshColors.of(context);
    final WorkspaceFileType type = detectWorkspaceFile(widget.name);
    final String ext = widget.name.contains('.') ? widget.name.substring(widget.name.lastIndexOf('.') + 1).toUpperCase() : '';

    return WearPage(
      title: widget.name,
      subtitle: type.label,
      leading: IconButton(
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
        iconSize: round ? 15 : 17,
        icon: const Icon(Icons.arrow_back_ios_new),
        onPressed: () => Navigator.of(context).pop(),
      ),
      trailing: <Widget>[
        _downloadAction(round: round, task: _task, onStart: _startDownload),
      ],
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _DownloadPanel(task: _task, round: round, theme: theme, colors: colors, onCancel: () => widget.state.downloadManager.cancel(widget.sessionId, widget.path)),
            Icon(type.icon, size: round ? 34 : 40, color: colors.textTertiary),
            const SizedBox(height: 6),
            Text(
              widget.name,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: round ? 11 : 12,
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.onSurface,
                decoration: TextDecoration.none,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${type.label}${ext.isEmpty ? '' : ' ($ext)'} · ${formatBytes(widget.size)}',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: round ? 9 : 10, color: colors.textTertiary, decoration: TextDecoration.none),
            ),
            const SizedBox(height: 8),
            Text(
              '应用内不支持预览，可下载后用其他应用打开。',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: round ? 9 : 10, color: colors.textTertiary, height: 1.35, decoration: TextDecoration.none),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: (_task?.running ?? false) ? null : _startDownload,
                icon: Icon(Icons.download_outlined, size: round ? 13 : 15),
                label: Text('下载到手表', style: TextStyle(fontSize: round ? 10 : 11)),
                style: OutlinedButton.styleFrom(
                  minimumSize: Size.zero,
                  padding: EdgeInsets.symmetric(vertical: round ? 6 : 8),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
