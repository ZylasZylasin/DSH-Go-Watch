import 'package:dsh_remote/dsh_remote.dart';
import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../theme/dsh_theme.dart';
import '../wear/round_menu.dart';
import '../wear/shape.dart';
import '../wear/shell.dart';
import 'new_session_page.dart';
import 'prompt_page.dart';
import 'session_page.dart';
import 'settings_page.dart';
import 'archived_sessions_page.dart';

class SessionsPage extends StatelessWidget {
  const SessionsPage({super.key, required this.state});

  final AppState state;

  /// 置顶优先，其次按更新时间；隐藏已归档与子代理会话。
  List<SessionSummary> _visibleSessions() {
    final List<SessionSummary> list = state.sessions.where((SessionSummary s) {
      if (state.isArchived(s.sessionId)) return false;
      if (s.blank) return false;
      if (s.parentSessionId != null && s.parentSessionId!.isNotEmpty) return false;
      if (s.origin == 'subagent') return false;
      return true;
    }).toList();
    list.sort((SessionSummary a, SessionSummary b) {
      final bool pa = state.isPinned(a.sessionId);
      final bool pb = state.isPinned(b.sessionId);
      if (pa != pb) return pa ? -1 : 1;
      return b.updatedAt.compareTo(a.updatedAt);
    });
    return list;
  }

  /// 标题为空时用工作区名兜底，实在没有就「未命名会话」。
  String _titleFor(SessionSummary s) {
    final String? title = s.projections.title;
    if (title != null && title.trim().isNotEmpty) return title.trim();
    for (final Workspace w in state.workspaces) {
      if (w.sessionIds.contains(s.sessionId)) {
        final String name = w.title.isNotEmpty ? w.title : w.path;
        if (name.isNotEmpty) return '$name · 未命名';
      }
    }
    return '未命名会话';
  }

  /// 会话长按菜单：重命名、置顶/取消置顶、归档。
  Future<void> _showActions(BuildContext context, SessionSummary session, String title) async {
    final bool pinned = state.isPinned(session.sessionId);
    final String? action = await showRoundMenu(
      context,
      title: title,
      items: <RoundMenuItem>[
        RoundMenuItem('重命名', 'rename', icon: Icons.drive_file_rename_outline),
        RoundMenuItem(pinned ? '取消置顶' : '置顶', 'pin', icon: Icons.push_pin_outlined),
        RoundMenuItem('归档', 'archive', icon: Icons.archive_outlined),
      ],
    );
    if (action == null || !context.mounted) return;
    if (action == 'rename') {
      await _rename(context, session, title);
      return;
    }
    if (action == 'pin') {
      await state.togglePin(session.sessionId);
      return;
    }
    if (action == 'archive') {
      final bool running = state.isSessionRunning(session);
      if (running) {
        final bool ok = await showRoundConfirm(
          context,
          title: '会话正在运行',
          message: '归档会停止它正在进行的工作。继续？',
          confirmLabel: '归档',
          danger: true,
        );
        if (!ok || !context.mounted) return;
      }
      final bool done = await state.archiveSession(session.sessionId, stopActivity: true);
      if (!done && context.mounted) {
        await showRoundNotice(
          context,
          title: '归档失败',
          message: state.freshError ?? '请稍后再试',
        );
      }
    }
  }

  /// 重命名会话：输入新名称 → `session/rename`；失败弹提示。
  Future<void> _rename(BuildContext context, SessionSummary session, String title) async {
    final String? name = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => TextEditPage(hint: '会话名称', initial: title),
      ),
    );
    if (name == null || !context.mounted) return;
    final String trimmed = name.trim();
    if (trimmed.isEmpty) {
      await showRoundNotice(context, title: '重命名失败', message: '名称不能为空');
      return;
    }
    if (trimmed == title.trim()) return;
    final String? renamed = await state.renameSession(session.sessionId, trimmed);
    if (renamed == null && context.mounted) {
      await showRoundNotice(context, title: '重命名失败', message: state.freshError ?? '请稍后再试');
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool round = WearShape.roundOf(context);
    final DshColors colors = DshColors.of(context);
    final RemoteConnectionState? connection = state.connection;
    final String transport = connection?.transport ?? '';
    final String statusText = switch (connection?.phase) {
      RemoteConnectionPhase.connected => transport.isEmpty
          ? '已连接'
          : (transport == 'relay' && state.directFallbackLabel != null
              ? '已连接 · 中继（${state.directFallbackLabel}）'
              : '已连接 · $transport'),
      RemoteConnectionPhase.connecting => state.directEnabled ? '连接中… · 直连失败自动切中继' : '连接中…',
      RemoteConnectionPhase.reconnecting =>
        state.directEnabled ? '重连中… · 直连失败自动切中继' : '重连中 · ${connection?.failure?.code ?? ''}',
      RemoteConnectionPhase.failed => '断开 · ${connection?.failure?.code ?? ''}',
      RemoteConnectionPhase.closed => '已断开',
      null => '未连接',
    };
    final List<SessionSummary> sessions = _visibleSessions();

    return WearPage(
      title: state.host?.name ?? '会话',
      subtitle: statusText,
      leading: IconButton(
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
        iconSize: round ? 15 : 17,
        icon: const Icon(Icons.arrow_back_ios_new),
        // 返回主机列表，不断开连接；断开请在设置里手动操作。
        onPressed: () => state.openHostList(),
      ),
      trailing: wearHeaderActions(context, <WearAction>[
        WearAction(Icons.add, '新建会话', () async {
          final String? sessionId = await Navigator.of(context).push<String>(
            MaterialPageRoute<String>(builder: (_) => NewSessionPage(state: state)),
          );
          if (sessionId == null || !context.mounted) return;
          await Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => SessionPage(state: state, sessionId: sessionId, title: null),
            ),
          );
        }),
        WearAction(Icons.refresh, '刷新列表', () => state.refreshSessions()),
        WearAction(
          Icons.settings_outlined,
          '设置',
          () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => SettingsPage(state: state)),
          ),
        ),
        WearAction(
          Icons.archive_outlined,
          '已归档',
          () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => ArchivedSessionsPage(state: state)),
          ),
        ),
      ]),
      child: sessions.isEmpty
          ? Center(
              child: Text(
                '还没有会话。\n点右上角 + 新建一个。',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: round ? 10 : 11, color: colors.textTertiary, height: 1.4),
              ),
            )
          : ListView.separated(
              padding: EdgeInsets.zero,
              itemCount: sessions.length,
              separatorBuilder: (_, __) => const SizedBox(height: 5),
              itemBuilder: (BuildContext context, int index) {
                final SessionSummary session = sessions[index];
                final String title = _titleFor(session);
                final int approvals = state.approvalsFor(session.sessionId).length;
                final bool pinned = state.isPinned(session.sessionId);
                final bool running = state.isSessionRunning(session);
                return WearTile(
                  title: title,
                  subtitle: <String>[
                    if (pinned) '置顶',
                    _ago(session.updatedAt),
                    if (running) '运行中',
                  ].join(' · '),
                  trailingText: approvals > 0 ? '$approvals 待批' : null,
                  accent: approvals > 0 || running || pinned,
                  icon: approvals > 0
                      ? Icons.gpp_maybe_outlined
                      : (pinned ? Icons.push_pin_outlined : Icons.chat_bubble_outline),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => SessionPage(state: state, sessionId: session.sessionId, title: title),
                    ),
                  ),
                  onLongPress: () => _showActions(context, session, title),
                );
              },
            ),
    );
  }

  static String _ago(DateTime time) {
    final Duration d = DateTime.now().difference(time);
    if (d.inMinutes < 1) return '刚刚';
    if (d.inMinutes < 60) return '${d.inMinutes} 分钟前';
    if (d.inHours < 24) return '${d.inHours} 小时前';
    return '${d.inDays} 天前';
  }
}
