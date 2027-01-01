import 'package:flutter/material.dart';

import '../theme/dsh_theme.dart';
import 'metrics.dart';
import 'shape.dart';

/// 手表页面外壳：圆屏走圆形安全区（内切正方形），方屏走圆角矩形全宽。
class WearShell extends StatelessWidget {
  const WearShell({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final bool round = WearShape.roundOf(context);
    final DshSurfaces? s = DshSurfaces.maybeOf(context);
    final Color top = s?.backdropTop ?? Theme.of(context).colorScheme.surface;
    final Color bottom = s?.backdropBottom ?? Theme.of(context).colorScheme.surface;
    final Size size = MediaQuery.sizeOf(context);
    // 圆屏：横向按内切正方形让出 14%，纵向顶部再多让一些，
    // 否则顶部这一行会被圆弧切掉（真机 466×466 实测过）。
    final double sideInset = round ? size.shortestSide * 0.155 : 8;
    final double topInset = round ? size.shortestSide * 0.135 : WearMetrics.s(10);
    final double bottomInset = round ? size.shortestSide * 0.07 : WearMetrics.s(10);

    // 必须有 Material 祖先：WearPage 里的大量 IconButton / InkWell / TextButton
    // 在 hover 时会走 Material.of(context)，缺了它直接 Null check 崩（真机白屏实证）。
    return Material(
      type: MaterialType.transparency,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[top, bottom],
          ),
        ),
        child: ClipPath(
          clipper: round ? _CircleClipper() : null,
          child: Padding(
            padding: EdgeInsets.only(left: sideInset, right: sideInset, top: topInset, bottom: bottomInset),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _CircleClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) => Path()..addOval(Offset.zero & size);

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

/// 顶栏最多直接放两个图标：圆屏可用宽度只有 ~160dp，图标一多标题就被挤成一条缝。
/// 其余收进「更多」菜单。
class WearAction {
  const WearAction(this.icon, this.label, this.onTap);

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
}

List<Widget> wearHeaderActions(BuildContext context, List<WearAction> actions) {
  final bool round = WearShape.roundOf(context);
  final double size = round ? 15 : 17;
  final List<Widget> out = <Widget>[];
  final int inline = actions.length <= 2 ? actions.length : 1;
  for (int i = 0; i < inline; i++) {
    final WearAction action = actions[i];
    out.add(IconButton(
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
      iconSize: size,
      icon: Icon(action.icon),
      tooltip: action.label,
      onPressed: action.onTap,
    ));
  }
  if (actions.length > inline) {
    final List<WearAction> rest = actions.sublist(inline);
    out.add(
      PopupMenuButton<int>(
        padding: EdgeInsets.zero,
        iconSize: size,
        icon: const Icon(Icons.more_vert),
        tooltip: '更多',
        itemBuilder: (BuildContext context) => <PopupMenuEntry<int>>[
          for (int i = 0; i < rest.length; i++)
            PopupMenuItem<int>(
              value: i,
              height: round ? 32 : 40,
              child: Text(rest[i].label, style: TextStyle(fontSize: round ? 10 : 11)),
            ),
        ],
        onSelected: (int index) => rest[index].onTap?.call(),
      ),
    );
  }
  return out;
}

/// 标题 + 内容的手表页面骨架。
class WearPage extends StatelessWidget {
  const WearPage({
    super.key,
    this.title,
    this.subtitle,
    this.subtitleTrailing,
    this.trailing = const <Widget>[],
    this.leading,
    required this.child,
  });

  final String? title;
  final String? subtitle;

  /// 85：跟在副标题右侧的小部件（如可点的上下文圆环）。
  final Widget? subtitleTrailing;
  final List<Widget> trailing;
  final Widget? leading;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DshColors colors = DshColors.of(context);
    final bool round = WearShape.roundOf(context);
    return WearShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (title != null)
            Padding(
              padding: EdgeInsets.only(bottom: round ? 4 : 6),
              child: Row(
                children: <Widget>[
                  if (leading != null) ...<Widget>[leading!, const SizedBox(width: 2)],
                  Expanded(
                    child: Column(
                      // 圆屏下标题居中：左上角的圆弧会把左对齐的文字切掉（466×466 真机实测）。
                      crossAxisAlignment: round ? CrossAxisAlignment.center : CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          title!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: round ? TextAlign.center : TextAlign.start,
                          style: TextStyle(
                            fontSize: round ? 14 : 16,
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        if (subtitle != null || subtitleTrailing != null)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: round ? MainAxisAlignment.center : MainAxisAlignment.start,
                            children: <Widget>[
                              if (subtitle != null)
                                Flexible(
                                  child: Text(
                                    subtitle!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: round ? TextAlign.center : TextAlign.start,
                                    style: TextStyle(fontSize: 10.5, color: colors.textTertiary),
                                  ),
                                ),
                              if (subtitleTrailing != null) ...<Widget>[
                                const SizedBox(width: 4),
                                subtitleTrailing!,
                              ],
                            ],
                          ),
                      ],
                    ),
                  ),
                  ...trailing,
                ],
              ),
            ),
          Expanded(child: child),
        ],
      ),
    );
  }
}

/// 原版设置页里的「玻璃卡片 + 细线」条目。
class WearTile extends StatelessWidget {
  const WearTile({
    super.key,
    required this.title,
    this.subtitle,
    this.trailingText,
    this.onTap,
    this.onLongPress,
    this.accent,
    this.icon,
  });

  final String title;
  final String? subtitle;
  final String? trailingText;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool? accent;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DshColors colors = DshColors.of(context);
    final DshSurfaces? surfaces = DshSurfaces.maybeOf(context);
    final bool round = WearShape.roundOf(context);
    return Material(
      color: surfaces?.card.fallbackFill ?? theme.colorScheme.surfaceContainerHigh,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(round ? 18 : 12),
        side: BorderSide(color: surfaces?.card.hairline ?? theme.colorScheme.outlineVariant, width: 0.6),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(round ? 18 : 12),
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: WearMetrics.s(round ? 10 : 12),
            vertical: WearMetrics.s(round ? 6 : 8),
          ),
          child: Row(
            children: <Widget>[
              if (icon != null) ...<Widget>[
                Icon(icon, size: round ? 14 : 16, color: colors.textTertiary),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: round ? 11.5 : 12.5,
                        fontWeight: FontWeight.w500,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: round ? 9 : 10, color: colors.textTertiary),
                      ),
                  ],
                ),
              ),
              if (trailingText != null)
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Text(
                    trailingText!,
                    style: TextStyle(
                      fontSize: round ? 10 : 11,
                      color: accent == true ? theme.colorScheme.primary : colors.textTertiary,
                    ),
                  ),
                ),
              if (onTap != null)
                Icon(Icons.chevron_right, size: round ? 14 : 16, color: colors.textDisabled),
            ],
          ),
        ),
      ),
    );
  }
}
