import 'package:flutter/material.dart';

import '../diag/crash_report.dart';
import '../state/app_state.dart';
import '../state/session_cache.dart';
import '../theme/dsh_theme.dart';
import '../wear/shape.dart';
import '../wear/shell.dart';

/// 储存管理：占用分项 + 一键清理缓存/崩溃日志（不动登录令牌）。
class StoragePage extends StatefulWidget {
  const StoragePage({super.key, required this.state});

  final AppState state;

  @override
  State<StoragePage> createState() => _StoragePageState();
}

class _StoragePageState extends State<StoragePage> {
  Map<String, Object?> _info = const <String, Object?>{};
  bool _loading = true;
  String? _message;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final Map<String, Object?> info = await widget.state.storageInfo();
    if (!mounted) return;
    setState(() {
      _info = info;
      _loading = false;
    });
  }

  static String _fmt(int? bytes) {
    if (bytes == null) return '—';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1048576) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1073741824) return '${(bytes / 1048576).toStringAsFixed(1)} MB';
    return '${(bytes / 1073741824).toStringAsFixed(2)} GB';
  }

  @override
  Widget build(BuildContext context) {
    final bool round = WearShape.roundOf(context);
    final DshColors colors = DshColors.of(context);
    final int sessionCache = SessionCache.totalBytes();
    final int crash = (_info['crashBytes'] as num?)?.toInt() ?? 0;
    final int files = (_info['filesBytes'] as num?)?.toInt() ?? 0;
    final int cache = (_info['cacheBytes'] as num?)?.toInt() ?? 0;
    final int free = (_info['freeBytes'] as num?)?.toInt() ?? 0;
    final int total = (_info['totalBytes'] as num?)?.toInt() ?? 0;

    return WearPage(
      title: '储存管理',
      subtitle: total > 0 ? '可用 ${_fmt(free)} / 共 ${_fmt(total)}' : '占用明细',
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
                  icon: Icons.chat_bubble_outline,
                  title: '会话缓存',
                  subtitle: '看过的消息本地副本',
                  trailingText: _fmt(sessionCache),
                  onTap: () async {
                    SessionCache.clear();
                    setState(() => _message = '会话缓存已清除');
                  },
                ),
                const SizedBox(height: 4),
                WearTile(
                  icon: Icons.bug_report_outlined,
                  title: '崩溃日志',
                  subtitle: '上次崩溃的堆栈与 logcat',
                  trailingText: _fmt(crash),
                  onTap: () async {
                    await CrashReporter.clearCrashFile();
                    setState(() => _message = '崩溃日志已清除');
                    await _load();
                  },
                ),
                const SizedBox(height: 4),
                WearTile(
                  icon: Icons.sd_storage_outlined,
                  title: '应用数据',
                  subtitle: '偏好、令牌、文件目录',
                  trailingText: _fmt(files),
                ),
                const SizedBox(height: 4),
                WearTile(
                  icon: Icons.folder_outlined,
                  title: '系统缓存目录',
                  subtitle: _info['cachePath']?.toString() ?? '',
                  trailingText: _fmt(cache),
                ),
                if (_message != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      _message!,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 9, color: colors.textTertiary),
                    ),
                  ),
              ],
            ),
    );
  }
}
