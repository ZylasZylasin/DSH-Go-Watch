import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../diag/crash_report.dart';
import '../theme/dsh_theme.dart';
import '../wear/shape.dart';
import '../wear/shell.dart';

/// 崩溃页：机型 + Android 版本 + 时间 + 崩溃原文，一键复制（粘到聊天里就能定位）。
class CrashPage extends StatefulWidget {
  const CrashPage({super.key, this.stored, this.onContinue});

  /// 上次启动留下的崩溃原文（冷启动时从磁盘读）。
  final String? stored;

  /// 「继续使用」回调；null 表示只是查看，返回即可。
  final VoidCallback? onContinue;

  @override
  State<CrashPage> createState() => _CrashPageState();
}

class _CrashPageState extends State<CrashPage> {
  String _text = '';
  bool _copied = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final String text = await CrashReporter.composeForCopy(stored: widget.stored);
    if (mounted) setState(() => _text = text);
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _text));
    if (mounted) setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) {
    final bool round = WearShape.roundOf(context);
    final ThemeData theme = Theme.of(context);
    final DshColors colors = DshColors.of(context);
    final DeviceInfo device = CrashReporter.device;

    return WearPage(
      title: '崩溃日志',
      subtitle: '${device.release} · ${device.shape}',
      trailing: <Widget>[
        IconButton(
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
          iconSize: round ? 15 : 17,
          icon: Icon(_copied ? Icons.check : Icons.copy_all_outlined),
          color: _copied ? theme.colorScheme.primary : null,
          onPressed: _copy,
          tooltip: '复制全部',
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Container(
            padding: EdgeInsets.symmetric(horizontal: round ? 8 : 10, vertical: 5),
            decoration: BoxDecoration(
              color: (DshSurfaces.maybeOf(context)?.card.fallbackFill ?? theme.colorScheme.surfaceContainerHigh),
              borderRadius: BorderRadius.circular(round ? 12 : 10),
            ),
            child: Text(
              '${device.display}\nApp ${device.appVersion} · 屏幕${device.shape}',
              style: TextStyle(fontSize: round ? 8.5 : 9.5, color: colors.textTertiary, height: 1.35),
            ),
          ),
          const SizedBox(height: 4),
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: (DshSurfaces.maybeOf(context)?.card.fallbackFill ?? theme.colorScheme.surfaceContainerHigh),
                borderRadius: BorderRadius.circular(round ? 12 : 10),
              ),
              child: SingleChildScrollView(
                child: SelectableText(
                  _text.isEmpty ? '读取中…' : _text,
                  style: TextStyle(
                    fontSize: round ? 7.5 : 8.5,
                    height: 1.3,
                    fontFamily: 'monospace',
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 5),
          Row(
            children: <Widget>[
              FilledButton.tonal(
                onPressed: _copy,
                style: FilledButton.styleFrom(
                  minimumSize: Size.zero,
                  padding: EdgeInsets.symmetric(horizontal: round ? 8 : 10, vertical: 5),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  textStyle: TextStyle(fontSize: round ? 9 : 10, fontWeight: FontWeight.w600),
                ),
                child: Text(_copied ? '已复制' : '复制日志'),
              ),
              const SizedBox(width: 5),
              if (widget.onContinue != null)
                FilledButton(
                  onPressed: () async {
                    await CrashReporter.clearLast();
                    widget.onContinue!();
                  },
                  style: FilledButton.styleFrom(
                    minimumSize: Size.zero,
                    padding: EdgeInsets.symmetric(horizontal: round ? 8 : 10, vertical: 5),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    textStyle: TextStyle(fontSize: round ? 9 : 10, fontWeight: FontWeight.w600),
                  ),
                  child: const Text('清除并继续'),
                )
              else
                TextButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  style: TextButton.styleFrom(
                    minimumSize: Size.zero,
                    padding: EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    textStyle: TextStyle(fontSize: round ? 9 : 10),
                  ),
                  child: const Text('返回'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
