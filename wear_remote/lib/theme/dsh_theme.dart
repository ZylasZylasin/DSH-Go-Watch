import 'package:flutter/material.dart';

import 'accent.dart';
import 'palette.dart';
import 'semantic_colors.dart';
import 'surfaces.dart';

export 'accent.dart';
export 'palette.dart';
export 'semantic_colors.dart';
export 'surfaces.dart';

/// 原版「手机端配色」的六套强调色，手表版全部保留。
const List<AppAccent> dshAccents = <AppAccent>[
  AppAccent.mist,
  AppAccent.daiqing,
  AppAccent.dusk,
  AppAccent.turquoise,
  AppAccent.amber,
  AppAccent.graphite,
];

AppAccent accentById(String? id) =>
    dshAccents.where((AppAccent a) => a.id == id).firstOrNull ?? AppAccent.mist;

/// 雾蓝玻璃（Mist Glass）：ColorScheme 与两个 ThemeExtension 都来自原版主题包，
/// 只去掉了主题包安装/壁纸那一层。
ThemeData dshTheme({
  required Brightness brightness,
  required AppAccent accent,
}) {
  final bool dark = brightness == Brightness.dark;
  final ColorScheme scheme = dark ? DshPalette.darkScheme(accent) : DshPalette.lightScheme(accent);
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    splashFactory: InkSparkle.splashFactory,
    extensions: <ThemeExtension<dynamic>>[
      dark ? DshSurfaces.dark(accent, blurEnabled: false) : DshSurfaces.light(accent, blurEnabled: false),
      DshColors.forAccent(brightness, accent),
    ],
  );
}
