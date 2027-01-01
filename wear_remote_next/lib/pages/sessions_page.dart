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
    final ThemeData theme = Theme.of(context);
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
      trailing: <Widget>[
        IconButton(
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
          iconSize: round ? 17 : 19,
          icon: const Icon(Icons.more_vert),
          tooltip: '更多',
          onPressed: () => _showMore(context),
        ),
      ],
      child: Column(
        children: <Widget>[
          Expanded(
            child: sessions.isEmpty
                ? Center(
                    child: Text(
                      '还没有会话。\n点底部「新建会话」开一个。',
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
                      final Color? bar = running
                          ? theme.colorScheme.primary
                          : (approvals > 0 ? theme.colorScheme.error : (pinned ? colors.textTertiary : null));
                      return _SessionTile(
                        round: round,
                        title: title,
                        subtitle: <String>[
                          if (pinned) '置顶',
                          _ago(session.updatedAt),
                        ].join(' · '),
                        bar: bar,
                        badge: approvals > 0 ? '$approvals 待批' : (running ? '运行中' : null),
                        badgeDanger: approvals > 0,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => SessionPage(state: state, sessionId: session.sessionId, title: title),
                          ),
                        ),
                        onLongPress: () => _showActions(context, session, title),
                      );
                    },
                  ),
          ),
          const SizedBox(height: 4),
          _NewSessionCapsule(round: round, onTap: () => _newSession(context)),
        ],
      ),
    );
  }

  Future<void> _newSession(BuildContext context) async {
    final String? sessionId = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(builder: (_) => NewSessionPage(state: state)),
    );
    if (sessionId == null || !context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SessionPage(state: state, sessionId: sessionId, title: null),
      ),
    );
  }

  /// 68：⋮ 菜单（刷新列表 / 设置 / 已归档）。
  Future<void> _showMore(BuildContext context) async {
    final String? action = await showRoundMenu(
      context,
      title: state.host?.name ?? '会话',
      items: const <RoundMenuItem>[
        RoundMenuItem('刷新列表', 'refresh', icon: Icons.refresh),
        RoundMenuItem('设置', 'settings', icon: Icons.settings_outlined),
        RoundMenuItem('已归档', 'archived', icon: Icons.archive_outlined),
      ],
    );
    if (action == null || !context.mounted) return;
    if (action == 'refresh') {
      state.refreshSessions();
    } else if (action == 'settings') {
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SettingsPage(state: state)));
    } else if (action == 'archived') {
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ArchivedSessionsPage(state: state)));
    }
  }

  static String _ago(DateTime time) {
    final Duration d = DateTime.now().difference(time);
    if (d.inMinutes < 1) return '刚刚';
    if (d.inMinutes < 60) return '${d.inMinutes} 分钟前';
    if (d.inHours < 24) return '${d.inHours} 小时前';
    return '${d.inDays} 天前';
  }
}

/// 68：会话卡片——左 3px 状态条（运行中=强调色 / 待批=砖玫红 / 置顶=灰）+ 右侧徽标。
class _SessionTile extends StatelessWidget {
  const _SessionTile({
    required this.round,
    required this.title,
    required this.subtitle,
    required this.bar,
    required this.badge,
    required this.badgeDanger,
    required this.onTap,
    required this.onLongPress,
  });

  final bool round;
  final String title;
  final String subtitle;
  final Color? bar;
  final String? badge;
  final bool badgeDanger;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DshColors colors = DshColors.of(context);
    final DshSurfaces? surfaces = DshSurfaces.maybeOf(context);
    final Color badgeColor = badgeDanger ? theme.colorScheme.error : theme.colorScheme.primary;
    return Material(
      color: surfaces?.card.fallbackFill ?? theme.colorScheme.surfaceContainerHigh,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(round ? 18 : 12),
        side: BorderSide(color: surfaces?.card.hairline ?? theme.colorScheme.outlineVariant, width: 0.6),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Row(
          children: <Widget>[
            Container(width: 3, height: 44, color: bar ?? Colors.transparent),
            Expanded(
              child: Padding(
                padding: EdgeInsets.fromLTRB(round ? 8 : 10, round ? 6 : 8, round ? 8 : 12, round ? 6 : 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: round ? 11.5 : 12.5, fontWeight: FontWeight.w500, color: theme.colorScheme.onSurface),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: round ? 9 : 10, color: colors.textTertiary),
                    ),
                  ],
                ),
              ),
            ),
            if (badge != null)
              Container(
                margin: const EdgeInsets.only(right: 8),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: badgeColor.withValues(alpha: 0.42), width: 0.6),
                ),
                child: Text(badge!, style: TextStyle(fontSize: round ? 8 : 8.5, color: badgeColor)),
              ),
          ],
        ),
      ),
    );
  }
}

/// 68：会话列表底部「＋ 新建会话」胶囊（主操作沉底）。
class _NewSessionCapsule extends StatelessWidget {
  const _NewSessionCapsule({required this.round, required this.onTap});

  final bool round;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.primary,
      borderRadius: BorderRadius.circular(999),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: round ? 30 : 34,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Icon(Icons.add, size: round ? 14 : 16, color: theme.colorScheme.onPrimary),
              const SizedBox(width: 4),
              Text(
                '新建会话',
                style: TextStyle(fontSize: round ? 10.5 : 11.5, fontWeight: FontWeight.w600, color: theme.colorScheme.onPrimary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
