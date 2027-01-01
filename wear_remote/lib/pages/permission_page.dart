import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../theme/dsh_theme.dart';
import '../wear/shape.dart';
import '../wear/shell.dart';

/// 权限预设：把会话的沙箱/审批档位切换成 read-only / workspace-write /
/// danger-full-access / auto。选 `auto` 就是「这个会话自动批准」。
class PermissionPage extends StatefulWidget {
  const PermissionPage({super.key, required this.state, required this.sessionId, this.current});

  final AppState state;
  final String sessionId;
  final String? current;

  @override
  State<PermissionPage> createState() => _PermissionPageState();
}

class _PermissionPageState extends State<PermissionPage> {
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    widget.state.loadPermissionPresets();
  }

  Future<void> _apply(String preset) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final ({bool ok, String? message}) result = await widget.state.setPermissionPreset(widget.sessionId, preset);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = result.ok ? null : (result.message ?? '切换失败');
    });
    if (result.ok && mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool round = WearShape.roundOf(context);
    final ThemeData theme = Theme.of(context);
    final DshColors colors = DshColors.of(context);
    final List<({String value, String name, String? description})> options = widget.state.permissionOptions;

    return WearPage(
      title: '权限预设',
      subtitle: widget.current == null ? '选择这个会话的档位' : '当前 ${widget.current}',
      leading: IconButton(
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
        iconSize: round ? 15 : 17,
        icon: const Icon(Icons.arrow_back_ios_new),
        onPressed: () => Navigator.of(context).pop(false),
      ),
      child: options.isEmpty
          ? Center(
              child: Text(
                _error ?? '主机没有返回权限清单。',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: round ? 10 : 11, color: _error == null ? colors.textTertiary : theme.colorScheme.error),
              ),
            )
          : Column(
              children: <Widget>[
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: round ? 9 : 10, color: theme.colorScheme.error),
                    ),
                  ),
                Expanded(
                  child: ListView.separated(
              padding: EdgeInsets.zero,
              itemCount: options.length,
              separatorBuilder: (_, __) => const SizedBox(height: 5),
              itemBuilder: (BuildContext context, int index) {
                final ({String value, String name, String? description}) option = options[index];
                final bool selected = option.value == widget.current;
                return WearTile(
                  title: option.name.isEmpty ? option.value : option.name,
                  subtitle: option.description ?? option.value,
                  trailingText: _busy ? '切换中…' : (selected ? '当前' : null),
                  accent: selected,
                  icon: selected ? Icons.check_circle_outline : Icons.circle_outlined,
                  onTap: _busy ? null : () => _apply(option.value),
                );
              },
            ),
                ),
              ],
            ),
    );
  }
}
