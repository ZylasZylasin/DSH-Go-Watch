import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../diag/crash_report.dart';
import '../theme/dsh_theme.dart';
import '../wear/shape.dart';
import '../wear/shell.dart';

/// 关于 / 开源许可：AGPL-3.0 声明、上游来源、修改清单、源码获取说明。
class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  static const String _upstreamUrl = 'https://github.com/ccch1mneyyy/dsh-Go';
  static const String _authorUrl = 'https://github.com/ZylasZylasin';
  static const String _siteUrl = 'https://zzoppi.top';

  static Future<void> _open(BuildContext context, String url) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    try {
      final bool ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      if (!ok) {
        messenger.showSnackBar(const SnackBar(content: Text('手表上没有可用浏览器', style: TextStyle(fontSize: 10))));
      }
    } on Object {
      messenger.showSnackBar(const SnackBar(content: Text('手表上没有可用浏览器', style: TextStyle(fontSize: 10))));
    }
  }

  static Widget _line(ThemeData theme, DshColors colors, bool round, String text, {bool bold = false, Color? color}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        text,
        style: TextStyle(
          fontSize: round ? 8.5 : 9.5,
          height: 1.35,
          fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
          color: color ?? theme.colorScheme.onSurface,
          decoration: TextDecoration.none,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool round = WearShape.roundOf(context);
    final ThemeData theme = Theme.of(context);
    final DshColors colors = DshColors.of(context);
    final DeviceInfo device = CrashReporter.device;

    return WearPage(
      title: '关于与开源许可',
      subtitle: 'AGPL-3.0',
      leading: IconButton(
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
        iconSize: round ? 15 : 17,
        icon: const Icon(Icons.arrow_back_ios_new),
        onPressed: () => Navigator.of(context).pop(),
      ),
      child: ListView(
        padding: EdgeInsets.zero,
        children: <Widget>[
          _line(theme, colors, round, '作者 ZylasZylasin · zzoppi.top', bold: true),
          _line(theme, colors, round, 'GitHub：https://github.com/ZylasZylasin'),
          _line(theme, colors, round, '网站：https://zzoppi.top'),
          _line(theme, colors, round, '邮箱：zylas.zzoppi@outlook.com'),
          const SizedBox(height: 4),
          _line(theme, colors, round, 'DSH Go Watch ${device.appVersion.isEmpty ? '0.1.0-next.5' : device.appVersion}', bold: true),
          _line(theme, colors, round, '包名 ai.dshgo.wear_remote。只保留远程主机功能的 Wear OS 客户端。'),
          const SizedBox(height: 4),
          _line(theme, colors, round, '许可：GNU AGPL-3.0', bold: true),
          _line(theme, colors, round, '本作品是 ccch1mneyyy/dsh-Go v1.9.1（AGPL-3.0）的衍生作品，整体同样以 AGPL-3.0 发布；许可证全文见随附源码包的 LICENSE 文件。'),
          _line(theme, colors, round, '上游协议层 dsh_remote / dsh_client 源码取自上游（协议源自 liguobao/ds-harness-remote，MIT）；主题文件来自上游 app/lib/themes（CikeSeven，MIT），保留原版权声明。'),
          const SizedBox(height: 4),
          _line(theme, colors, round, '修改清单（2026-12-15）', bold: true),
          _line(theme, colors, round, '1. 新增 wear_remote/ 全部应用代码（界面、远程主机、审批/提问、翻译、工作区文件、崩溃诊断等）。'),
          _line(theme, colors, round, '2. dsh_client workspace_upload.dart / session_api.dart：上传接口新增 onProgress 回调。'),
          _line(theme, colors, round, '3. dsh_remote tunnel_carrier.dart：实现分块上传进度回调。'),
          _line(theme, colors, round, '4. theme/accent.dart：移除 l10n 依赖并内置中文标签。'),
          const SizedBox(height: 4),
          _line(theme, colors, round, '源码获取：交付的完整源码包（zip）包含 wear_remote/、upstream/packages/、LICENSE、NOTICE、README.md；网络用户同样可获取对应源码。'),
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => _open(context, _upstreamUrl),
              icon: Icon(Icons.open_in_new, size: round ? 12 : 14),
              label: Text('打开上游仓库', style: TextStyle(fontSize: round ? 9.5 : 10.5)),
              style: OutlinedButton.styleFrom(
                minimumSize: Size.zero,
                padding: EdgeInsets.symmetric(vertical: round ? 6 : 8),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ),
          const SizedBox(height: 4),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => _open(context, _siteUrl),
              icon: Icon(Icons.public, size: round ? 12 : 14),
              label: Text('作者网站 zzoppi.top', style: TextStyle(fontSize: round ? 9.5 : 10.5)),
              style: OutlinedButton.styleFrom(
                minimumSize: Size.zero,
                padding: EdgeInsets.symmetric(vertical: round ? 6 : 8),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ),
          const SizedBox(height: 4),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => _open(context, _authorUrl),
              icon: Icon(Icons.code, size: round ? 12 : 14),
              label: Text('GitHub 开源仓库', style: TextStyle(fontSize: round ? 9.5 : 10.5)),
              style: OutlinedButton.styleFrom(
                minimumSize: Size.zero,
                padding: EdgeInsets.symmetric(vertical: round ? 6 : 8),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
      ),
    );
  }
}
