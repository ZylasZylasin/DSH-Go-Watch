import 'package:dsh_remote/dsh_remote.dart';
import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../theme/dsh_theme.dart';
import '../wear/round_menu.dart';
import '../wear/shape.dart';
import '../wear/shell.dart';
import 'session_page.dart';

/// 已归档会话：按更新时间倒序，可点开查看，也可取消归档回到会话列表。
class ArchivedSessionsPage extends StatefulWidget {
  const ArchivedSessionsPage({super.key, required this.state});

  final AppState state;

  @override
  State<ArchivedSessionsPage> createState() => _ArchivedSessionsPageState();
}

class _ArchivedSessionsPageState extends State<ArchivedSessionsPage> {
  @override
  void initState() {
    super.initState();
    widget.state.addListener(_onChanged);
  }

  @override
  void dispose() {
    widget.state.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  List<SessionSummary> _archived() {
    final List<SessionSummary> list = widget.state.sessions.where((SessionSummary s) {
      if (!widget.state.isArchived(s.sessionId)) return false;
      if (s.blank) return false;
      if (s.parentSessionId != null && s.parentSessionId!.isNotEmpty) return false;
      if (s.origin == 'subagent') return false;
      return true;
    }).toList();
    list.sort((SessionSummary a, SessionSummary b) => b.updatedAt.compareTo(a.updatedAt));
    return list;
  }

  String _titleFor(SessionSummary s) {
    final String? title = s.projections.title;
    if (title != null && title.trim().isNotEmpty) return title.trim();
    for (final Workspace w in widget.state.workspaces) {
      if (w.sessionIds.contains(s.sessionId)) {
        final String name = w.title.isNotEmpty ? w.title : w.path;
        if (name.isNotEmpty) return '$name · 未命名';
      }
    }
    return '未命名会话';
  }

  Future<void> _restore(SessionSummary session, String title) async {
    final bool ok = await widget.state.unarchiveSession(session.sessionId);
    if (!mounted) return;
    if (!ok) {
      await showRoundNotice(
        context,
        title: '取消归档失败',
        message: widget.state.freshError ?? '请稍后再试',
      );
    }
  }

  Future<void> _showActions(SessionSummary session, String title) async {
    final String? action = await showRoundMenu(
      context,
      title: title,
      items: <RoundMenuItem>[
        RoundMenuItem('打开查看', 'open', icon: Icons.chat_bubble_outline),
        RoundMenuItem('取消归档', 'restore', icon: Icons.unarchive_outlined),
      ],
    );
    if (!mounted || action == null) return;
    if (action == 'open') {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => SessionPage(state: widget.state, sessionId: session.sessionId, title: title),
        ),
      );
    } else if (action == 'restore') {
      await _restore(session, title);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool round = WearShape.roundOf(context);
    final DshColors colors = DshColors.of(context);
    final List<SessionSummary> sessions = _archived();

    return WearPage(
      title: '已归档',
      subtitle: '${sessions.length} 个会话',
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
          onPressed: () => widget.state.refreshSessions(),
        ),
      ],
      child: sessions.isEmpty
          ? Center(
              child: Text(
                '没有已归档的会话。',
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
                return WearTile(
                  title: title,
                  subtitle: _ago(session.updatedAt),
                  icon: Icons.archive_outlined,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => SessionPage(state: widget.state, sessionId: session.sessionId, title: title),
                    ),
                  ),
                  onLongPress: () => _showActions(session, title),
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
