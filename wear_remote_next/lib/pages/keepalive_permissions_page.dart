import 'package:flutter/material.dart';

import '../diag/keep_alive.dart';
import '../theme/dsh_theme.dart';
import '../wear/shape.dart';
import '../wear/shell.dart';

/// 保活权限检查：逐项显示 通知权限 / 电池优化 / 无障碍 / 自启动 的状态与「去开启」。
class KeepAlivePermissionsPage extends StatefulWidget {
  const KeepAlivePermissionsPage({super.key});

  @override
  State<KeepAlivePermissionsPage> createState() => _KeepAlivePermissionsPageState();
}

class _KeepAlivePermissionsPageState extends State<KeepAlivePermissionsPage> {
  Map<String, bool> _perms = const <String, bool>{};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final Map<String, bool> p = await KeepAliveBridge.permissions();
    if (!mounted) return;
    setState(() {
      _perms = p;
      _loading = false;
    });
  }

  Future<void> _open(String kind) async {
    await KeepAliveBridge.open(kind);
    // 回到本页后重新检查状态
    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final bool round = WearShape.roundOf(context);
    final DshColors colors = DshColors.of(context);
    final bool notification = _perms['notification'] ?? false;
    final bool battery = _perms['battery'] ?? false;
    final bool accessibility = _perms['accessibility'] ?? false;

    return WearPage(
      title: '保活权限',
      subtitle: '后台保活需要的系统授权',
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
          onPressed: _load,
        ),
      ],
      child: _loading
          ? const Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)))
          : ListView(
              padding: EdgeInsets.zero,
              children: <Widget>[
                WearTile(
                  icon: Icons.notifications_outlined,
                  title: '通知权限',
                  subtitle: notification ? '已授权' : '未授权，前台服务通知会被拦',
                  trailingText: notification ? '已开' : '去开启',
                  accent: notification,
                  onTap: () => _open('notification'),
                ),
                const SizedBox(height: 4),
                WearTile(
                  icon: Icons.battery_saver_outlined,
                  title: '电池优化豁免',
                  subtitle: battery ? '已豁免' : '未豁免，系统可能回收后台',
                  trailingText: battery ? '已开' : '去开启',
                  accent: battery,
                  onTap: () => _open('battery'),
                ),
                const SizedBox(height: 4),
                WearTile(
                  icon: Icons.accessibility_new,
                  title: '无障碍服务',
                  subtitle: accessibility ? '已启用' : '未启用（需在系统无障碍里手动开启）',
                  trailingText: accessibility ? '已开' : '去开启',
                  accent: accessibility,
                  onTap: () => _open('accessibility'),
                ),
                const SizedBox(height: 4),
                WearTile(
                  icon: Icons.apps_outlined,
                  title: '自启动 / 后台运行',
                  subtitle: '在应用详情里允许后台运行',
                  trailingText: '去设置',
                  onTap: () => _open('autostart'),
                ),
                const SizedBox(height: 8),
              ],
            ),
    );
  }
}
