import 'package:flutter/material.dart';

class RoundMenuItem {
  const RoundMenuItem(this.label, this.value, {this.color, this.icon});

  final String label;
  final String value;
  final Color? color;
  final IconData? icon;
}

/// 圆屏安全的操作菜单：单列紧凑按钮，整体可滚动，不用 AlertDialog 的
/// content+actions 混排（圆屏高度受限时会重叠、底部被圆弧裁掉）。
Future<String?> showRoundMenu(
  BuildContext context, {
  required String title,
  required List<RoundMenuItem> items,
  String cancelLabel = '取消',
}) {
  final ThemeData theme = Theme.of(context);
  return showDialog<String>(
    context: context,
    builder: (BuildContext dialogContext) => Dialog(
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 320,
          maxHeight: MediaQuery.sizeOf(context).height * 0.72,
        ),
        child: Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: theme.colorScheme.outlineVariant, width: 0.6),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.3,
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      for (final RoundMenuItem item in items)
                        InkWell(
                          onTap: () => Navigator.of(dialogContext).pop(item.value),
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            decoration: BoxDecoration(
                              border: Border(bottom: BorderSide(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5), width: 0.5)),
                            ),
                            child: Row(
                              children: <Widget>[
                                if (item.icon != null) ...<Widget>[
                                  Icon(item.icon, size: 13, color: item.color ?? theme.colorScheme.onSurface),
                                  const SizedBox(width: 6),
                                ],
                                Expanded(
                                  child: Text(
                                    item.label,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: item.color ?? theme.colorScheme.onSurface,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              InkWell(
                onTap: () => Navigator.of(dialogContext).pop(),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  child: Text(
                    cancelLabel,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 10.5, color: theme.colorScheme.onSurface.withValues(alpha: 0.6)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// 圆屏安全的确认框：标题 + 说明 + 确认/取消，单列紧凑。
Future<bool> showRoundConfirm(
  BuildContext context, {
  required String title,
  String? message,
  String confirmLabel = '确定',
  bool danger = false,
  String cancelLabel = '取消',
}) async {
  final ThemeData theme = Theme.of(context);
  final bool? ok = await showDialog<bool>(
    context: context,
    builder: (BuildContext dialogContext) => Dialog(
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 320, maxHeight: MediaQuery.sizeOf(context).height * 0.72),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: danger ? theme.colorScheme.error.withValues(alpha: 0.5) : theme.colorScheme.outlineVariant,
              width: 0.6,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: danger ? theme.colorScheme.error : theme.colorScheme.onSurface,
                ),
              ),
              if (message != null && message.trim().isNotEmpty) ...<Widget>[
                const SizedBox(height: 6),
                Flexible(
                  child: SingleChildScrollView(
                    child: Text(
                      message,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 10.5, height: 1.35, color: theme.colorScheme.onSurface.withValues(alpha: 0.85)),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                style: FilledButton.styleFrom(
                  minimumSize: Size.zero,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  backgroundColor: danger ? theme.colorScheme.error : null,
                  textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                ),
                child: Text(confirmLabel),
              ),
              const SizedBox(height: 4),
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                style: TextButton.styleFrom(
                  minimumSize: Size.zero,
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  textStyle: const TextStyle(fontSize: 10.5),
                ),
                child: Text(cancelLabel),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  return ok == true;
}

/// 圆屏安全的提示框：标题 + 内容 + 单个「好」。
Future<void> showRoundNotice(
  BuildContext context, {
  required String title,
  required String message,
  String okLabel = '好',
}) {
  final ThemeData theme = Theme.of(context);
  return showDialog<void>(
    context: context,
    builder: (BuildContext dialogContext) => Dialog(
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 320, maxHeight: MediaQuery.sizeOf(context).height * 0.72),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: theme.colorScheme.outlineVariant, width: 0.6),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: theme.colorScheme.onSurface),
              ),
              const SizedBox(height: 6),
              Flexible(
                child: SingleChildScrollView(
                  child: Text(
                    message,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 10.5, height: 1.35, color: theme.colorScheme.onSurface.withValues(alpha: 0.85)),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                style: FilledButton.styleFrom(
                  minimumSize: Size.zero,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                ),
                child: Text(okLabel),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
