import 'package:flutter/material.dart';

/// 68：操作面板的一项。
class WearSheetItem {
  const WearSheetItem(this.label, this.value, {this.icon, this.trailing, this.danger = false});

  final String label;
  final String value;
  final IconData? icon;
  final String? trailing;
  final bool danger;
}

/// 68：操作面板的一组。
class WearSheetGroup {
  const WearSheetGroup(this.title, this.items);

  final String title;
  final List<WearSheetItem> items;
}

/// 68：圆屏底部操作面板（分组 + 图标 + 当前值）——把 ⋮ 的弹窗菜单换成底部弹层。
Future<String?> showWearSheet(
  BuildContext context, {
  required String title,
  String? subtitle,
  required List<WearSheetGroup> groups,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    elevation: 0,
    builder: (BuildContext sheetContext) {
      final ThemeData theme = Theme.of(sheetContext);
      final DshColorsX colors = DshColorsX.of(sheetContext);
      final double maxHeight = MediaQuery.sizeOf(sheetContext).height * 0.82;
      return ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHigh,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
            border: Border(top: BorderSide(color: theme.colorScheme.outlineVariant, width: 0.6)),
          ),
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Center(
                child: Container(
                  width: 32,
                  height: 3.5,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: theme.colorScheme.onSurface),
              ),
              if (subtitle != null && subtitle.trim().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 1, bottom: 2),
                  child: Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 9, color: colors.textTertiary),
                  ),
                ),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      for (final WearSheetGroup group in groups) ...<Widget>[
                        Padding(
                          padding: const EdgeInsets.only(left: 4, top: 7, bottom: 3),
                          child: Text(
                            group.title,
                            style: TextStyle(
                              fontSize: 8.5,
                              letterSpacing: 0.6,
                              color: colors.textTertiary,
                            ),
                          ),
                        ),
                        for (final WearSheetItem item in group.items)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 3),
                            child: Material(
                              color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.55),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                                side: BorderSide(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.7), width: 0.5),
                              ),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: () => Navigator.of(sheetContext).pop(item.value),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                                  child: Row(
                                    children: <Widget>[
                                      if (item.icon != null) ...<Widget>[
                                        Icon(item.icon, size: 13, color: item.danger ? theme.colorScheme.error : colors.textTertiary),
                                        const SizedBox(width: 6),
                                      ],
                                      Expanded(
                                        child: Text(
                                          item.label,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            color: item.danger ? theme.colorScheme.error : theme.colorScheme.onSurface,
                                          ),
                                        ),
                                      ),
                                      if (item.trailing != null && item.trailing!.isNotEmpty)
                                        Padding(
                                          padding: const EdgeInsets.only(left: 4),
                                          child: ConstrainedBox(
                                            constraints: const BoxConstraints(maxWidth: 96),
                                            child: Text(
                                              item.trailing!,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(fontSize: 8.5, color: colors.textTertiary),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                      const SizedBox(height: 2),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// 只取 textTertiary 的轻量封装，避免这个文件依赖整个 DshColors 主题扩展类型。
class DshColorsX {
  const DshColorsX(this.textTertiary);

  final Color textTertiary;

  static DshColorsX of(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return DshColorsX(theme.colorScheme.onSurfaceVariant);
  }
}
