import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../state/app_state.dart';
import '../theme/dsh_theme.dart';
import '../wear/shape.dart';
import '../wear/shell.dart';
import 'settings_page.dart';

/// 登录页：手表上显示二维码，同时开一个局域网网页，手机扫码或直接打开网页都能登录。
class LoginPage extends StatelessWidget {
  const LoginPage({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final bool round = WearShape.roundOf(context);
    final bool loggingIn = state.phase == RemotePhase.loggingIn;
    final String? url = state.loginUrl;
    final String? lanUrl = state.lan.url;
    final ThemeData theme = Theme.of(context);
    final DshColors colors = DshColors.of(context);

    return WearPage(
      title: '连接主机',
      subtitle: loggingIn ? '手机扫码或打开网页' : '还没有登录',
      trailing: <Widget>[
        if (loggingIn)
          _MiniIcon(
            icon: Icons.close,
            onTap: () => state.cancelLogin(),
          ),
        // 没登录也要能进设置：看崩溃日志、开直连、改服务器地址。
        _MiniIcon(
          icon: Icons.settings_outlined,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => SettingsPage(state: state)),
          ),
        ),
      ],
      child: loggingIn
          ? Center(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    if (url != null)
                      Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: QrImageView(
                          data: url,
                          version: QrVersions.auto,
                          size: round ? 96 : 108,
                          backgroundColor: Colors.white,
                          padding: EdgeInsets.zero,
                          eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: Colors.black),
                          dataModuleStyle:
                              const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: Colors.black),
                        ),
                      )
                    else
                      const SizedBox(height: 96, width: 96, child: CircularProgressIndicator(strokeWidth: 2)),
                    const SizedBox(height: 8),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: Text(
                        lanUrl ?? '正在开启局域网网页…',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: round ? 9 : 10,
                          color: colors.textTertiary,
                          height: 1.3,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    if (url != null)
                      SizedBox(
                        width: round ? 132 : 150,
                        child: OutlinedButton.icon(
                          onPressed: () => _openOnWatch(context, url),
                          icon: Icon(Icons.open_in_new, size: round ? 11 : 12),
                          label: Text('在手表上登录', style: TextStyle(fontSize: round ? 9.5 : 10.5)),
                          style: OutlinedButton.styleFrom(
                            padding: EdgeInsets.symmetric(vertical: round ? 5 : 6, horizontal: 6),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                        ),
                      ),
                    const SizedBox(height: 4),
                    Text(
                      lanUrl == null ? '手机扫码 / 手表浏览器都能登录' : '手机打开上面地址，或点上面的按钮',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: round ? 8.5 : 9.5, color: colors.textDisabled),
                    ),
                    if (state.freshError != null) ...<Widget>[
                      const SizedBox(height: 6),
                      Text(
                        state.freshError!,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 9, color: theme.colorScheme.error),
                      ),
                    ],
                  ],
                ),
              ),
            )
          : Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Icon(Icons.watch_later_outlined, size: round ? 26 : 30, color: theme.colorScheme.primary),
                const SizedBox(height: 6),
                Text(
                  '手表只保留「远控电脑上的 DSH」这一条线',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: round ? 10 : 11, color: colors.textTertiary, height: 1.35),
                ),
                if (state.freshError != null) ...<Widget>[
                  const SizedBox(height: 6),
                  Text(
                    state.freshError!,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 9, color: theme.colorScheme.error),
                  ),
                ],
                const SizedBox(height: 10),
                SizedBox(
                  width: round ? 130 : 160,
                  child: FilledButton(
                    onPressed: () => state.startLogin(),
                    style: FilledButton.styleFrom(
                      backgroundColor: theme.colorScheme.primary,
                      foregroundColor: theme.colorScheme.onPrimary,
                      padding: EdgeInsets.symmetric(vertical: round ? 8 : 10),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      textStyle: TextStyle(fontSize: round ? 11 : 12, fontWeight: FontWeight.w600),
                    ),
                    child: const Text('开始登录'),
                  ),
                ),
              ],
            ),
    );
  }

  /// 手表上没有浏览器时给出明确提示，不要静默失败。
  Future<void> _openOnWatch(BuildContext context, String url) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    try {
      final bool ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      if (!ok) {
        messenger.showSnackBar(
          const SnackBar(content: Text('手表上没有可用浏览器，请用手机扫码登录', style: TextStyle(fontSize: 10))),
        );
      }
    } on Object {
      messenger.showSnackBar(
        const SnackBar(content: Text('手表上没有可用浏览器，请用手机扫码登录', style: TextStyle(fontSize: 10))),
      );
    }
  }
}

class _MiniIcon extends StatelessWidget {
  const _MiniIcon({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkResponse(
      onTap: onTap,
      radius: 16,
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: Icon(icon, size: 16, color: DshColors.of(context).textTertiary),
      ),
    );
  }
}
