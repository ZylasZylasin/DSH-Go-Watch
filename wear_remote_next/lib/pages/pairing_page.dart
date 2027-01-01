import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../state/app_state.dart';
import '../theme/dsh_theme.dart';
import '../wear/shape.dart';
import '../wear/shell.dart';

/// 添加电脑：手表这边只负责「开好网页 + 显示配对码」，
/// 手机打开局域网网页后拍照识别电脑上的二维码。
class PairingPage extends StatelessWidget {
  const PairingPage({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final bool round = WearShape.roundOf(context);
    final ThemeData theme = Theme.of(context);
    final DshColors colors = DshColors.of(context);
    final String? pairUrl = state.pairUrl;
    final String code = state.pairCode ?? '';

    return WearPage(
      title: '添加电脑',
      subtitle: state.pairDone
          ? '已添加 ${state.pairHost ?? ''}'
          : (state.pairError != null ? '出错了' : (code.isEmpty ? '手机扫码配对' : '输入电脑上的 8 位码')),
      leading: IconButton(
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
        iconSize: round ? 15 : 17,
        icon: const Icon(Icons.arrow_back_ios_new),
        onPressed: () => Navigator.of(context).pop(),
      ),
      trailing: <Widget>[
        if (code.isNotEmpty && !state.pairDone)
          IconButton(
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
            iconSize: round ? 15 : 17,
            icon: const Icon(Icons.close),
            onPressed: () => state.cancelPairing(),
          ),
      ],
      child: Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              if (state.pairDone) ...<Widget>[
                Icon(Icons.check_circle, size: round ? 30 : 34, color: theme.colorScheme.primary),
                const SizedBox(height: 6),
                Text(
                  '已添加电脑\n${state.pairHost ?? ''}',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: round ? 11 : 12, color: theme.colorScheme.onSurface, height: 1.4),
                ),
              ] else if (code.isNotEmpty) ...<Widget>[
                Text(
                  '在电脑的远程插件里输入：',
                  style: TextStyle(fontSize: round ? 9.5 : 10.5, color: colors.textTertiary),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: EdgeInsets.symmetric(horizontal: round ? 12 : 16, vertical: round ? 8 : 10),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primaryContainer.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(round ? 14 : 12),
                    border: Border.all(color: theme.colorScheme.primary.withValues(alpha: 0.5), width: 0.8),
                  ),
                  child: Text(
                    code,
                    style: TextStyle(
                      fontSize: round ? 20 : 24,
                      letterSpacing: 4,
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.onSurface,
                      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '等待电脑确认…',
                  style: TextStyle(fontSize: round ? 9 : 10, color: colors.textDisabled),
                ),
              ] else ...<Widget>[
                if (pairUrl != null) ...<Widget>[
                  Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
                    child: QrImageView(
                      data: pairUrl,
                      version: QrVersions.auto,
                      size: round ? 82 : 92,
                      backgroundColor: Colors.white,
                      padding: EdgeInsets.zero,
                      eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: Colors.black),
                      dataModuleStyle:
                          const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: Colors.black),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    pairUrl,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: round ? 8.5 : 9.5, color: colors.textTertiary),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '手机扫这个码打开网页，\n再拍下电脑上的配对二维码',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: round ? 8.5 : 9.5, color: colors.textDisabled, height: 1.35),
                  ),
                ] else
                  Text(
                    '局域网网页没起来，\n确认手表连着 WiFi。',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: round ? 9.5 : 10.5, color: theme.colorScheme.error),
                  ),
              ],
              if (state.pairError != null) ...<Widget>[
                const SizedBox(height: 6),
                Text(
                  state.pairError!,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 9, color: theme.colorScheme.error),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
