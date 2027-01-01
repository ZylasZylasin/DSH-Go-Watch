import 'package:dsh_remote/dsh_remote.dart';
import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../theme/dsh_theme.dart';
import '../wear/shape.dart';
import '../wear/shell.dart';

/// 新建会话：先选工作区（工作区决定会话的 cwd），也可以直接用主机当前目录。
class NewSessionPage extends StatefulWidget {
  const NewSessionPage({super.key, required this.state});

  final AppState state;

  @override
  State<NewSessionPage> createState() => _NewSessionPageState();
}

class _NewSessionPageState extends State<NewSessionPage> {
  String? _busyWorkspaceId;
  bool _busyDefault = false;

  Future<void> _create(String? workspaceId, {bool useDefault = false}) async {
    setState(() {
      _busyWorkspaceId = workspaceId;
      _busyDefault = useDefault;
    });
    final String? sessionId = await widget.state.createSession(workspaceId: workspaceId);
    if (!mounted) return;
    setState(() {
      _busyWorkspaceId = null;
      _busyDefault = false;
    });
    if (sessionId != null) Navigator.of(context).pop(sessionId);
  }

  @override
  Widget build(BuildContext context) {
    final bool round = WearShape.roundOf(context);
    final ThemeData theme = Theme.of(context);
    final DshColors colors = DshColors.of(context);
    final List<Workspace> workspaces = widget.state.workspaces;
    final String? error = widget.state.freshError;

    return WearPage(
      title: '新建会话',
      subtitle: workspaces.isEmpty ? '选目录或直接用主机当前目录' : '选一个工作区',
      leading: IconButton(
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
        iconSize: round ? 15 : 17,
        icon: const Icon(Icons.arrow_back_ios_new),
        onPressed: () => Navigator.of(context).pop(),
      ),
      child: ListView(
        padding: EdgeInsets.zero,
        children: <Widget>[
          WearTile(
            icon: Icons.folder_open,
            title: '主机当前目录',
            subtitle: '不带工作区，用 dsh web 的 cwd',
            trailingText: _busyDefault ? '创建中…' : null,
            accent: true,
            onTap: _busyDefault || _busyWorkspaceId != null ? null : () => _create(null, useDefault: true),
          ),
          if (workspaces.isNotEmpty) ...<Widget>[
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 4),
              child: Text(
                '工作区',
                style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w600, color: colors.textTertiary),
              ),
            ),
          ],
          for (final Workspace workspace in workspaces) ...<Widget>[
            WearTile(
              icon: Icons.folder_outlined,
              title: workspace.title.isEmpty ? workspace.path : workspace.title,
              subtitle: workspace.path,
              trailingText: _busyWorkspaceId == workspace.workspaceId ? '创建中…' : null,
              onTap: _busyWorkspaceId != null || _busyDefault
                  ? null
                  : () => _create(workspace.workspaceId),
            ),
            const SizedBox(height: 4),
          ],
          if (workspaces.isEmpty)
            Padding(
              padding: const EdgeInsets.all(6),
              child: Text(
                '主机上没有登记工作区。可以直接用「主机当前目录」建会话，\n或者到电脑上给 DSH 加一个工作区再来。',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: round ? 9 : 10, color: colors.textTertiary, height: 1.4),
              ),
            ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                error,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 9, color: theme.colorScheme.error),
              ),
            ),
          const SizedBox(height: 10),
        ],
      ),
    );
  }
}
