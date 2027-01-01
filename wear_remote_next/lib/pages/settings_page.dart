import 'package:dsh_remote/dsh_remote.dart';
import 'package:flutter/material.dart';

import '../diag/crash_report.dart';
import '../net/haptics.dart';
import '../net/translate.dart';
import '../state/app_state.dart';
import '../theme/dsh_theme.dart';
import '../widgets/rebuild_on_state.dart';
import '../wear/round_menu.dart';
import '../wear/shape.dart';
import '../wear/shell.dart';
import 'about_page.dart';
import 'crash_page.dart';
import 'downloads_page.dart';
import 'keepalive_permissions_page.dart';
import 'onboarding_page.dart';
import 'pairing_page.dart';
import 'prompt_page.dart';
import 'storage_page.dart';

/// 设置首页：只列分类入口，具体条目在各自的子页里。
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    // 首页也是推入路由：不监听 state 的话，翻译来源/账号等副标题不会刷新。
    return AnimatedBuilder(
      animation: state,
      builder: (BuildContext context, _) => _homeBody(context),
    );
  }

  Widget _homeBody(BuildContext context) {
    final bool round = WearShape.roundOf(context);
    final RemoteConnectionState? connection = state.connection;
    final RemoteHost? host = state.host;

    return WearPage(
      title: '设置',
      subtitle: '仅保留远程主机',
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
          WearTile(
            icon: Icons.computer,
            title: host == null ? '未选择主机' : host.name,
            subtitle: host == null ? '未连接' : (connection == null ? '未连接' : '${connection.phase.name} · ${connection.transport ?? 'control'}'),
            trailingText: '进入',
            onTap: () => _push(context, state, () => _HostSettingsPage(state: state)),
          ),
          const SizedBox(height: 10),
          _section(context, '连接'),
          WearTile(
            icon: Icons.wifi_tethering,
            title: '连接与网络',
            subtitle: connection == null ? '未连接' : '${connection.phase.name} · ${connection.transport ?? 'control'}',
            trailingText: '进入',
            onTap: () => _push(context, state, () => _NetworkSettingsPage(state: state)),
          ),
          const SizedBox(height: 4),
          WearTile(
            icon: Icons.qr_code_2,
            title: '添加电脑',
            subtitle: state.pairUrl ?? '局域网网页未启动',
            trailingText: '配对',
            onTap: () => _push(context, state, () => PairingPage(state: state)),
          ),
          const SizedBox(height: 10),
          _section(context, '界面'),
          WearTile(
            icon: Icons.palette_outlined,
            title: '外观',
            subtitle: '屏幕形状 · 配色 · 字体 · 动画',
            trailingText: state.accent.label,
            onTap: () => _push(context, state, () => _AppearanceSettingsPage(state: state)),
          ),
          const SizedBox(height: 4),
          WearTile(
            icon: Icons.vibration,
            title: '震动反馈',
            trailingText: '${state.hapticsEnabled ? '开' : '关'} · ${state.hapticStrength.label}',
            onTap: () => _push(context, state, () => _HapticsSettingsPage(state: state)),
          ),
          const SizedBox(height: 10),
          _section(context, '数据'),
          WearTile(
            icon: Icons.sd_storage_outlined,
            title: '存储',
            subtitle: '储存管理',
            trailingText: '查看',
            onTap: () => _push(context, state, () => StoragePage(state: state)),
          ),
          const SizedBox(height: 4),
          WearTile(
            icon: Icons.download_outlined,
            title: '下载管理',
            trailingText: '查看',
            onTap: () => _push(context, state, () => DownloadsPage(state: state)),
          ),
          const SizedBox(height: 10),
          _section(context, '其他'),
          WearTile(
            icon: Icons.translate,
            title: '翻译',
            subtitle: state.hostTranslateEnabled ? '宿主（电脑）' : '本机',
            trailingText: state.translatePreferred.label,
            onTap: () => _push(context, state, () => _TranslateSettingsPage(state: state)),
          ),
          const SizedBox(height: 4),
          WearTile(
            icon: Icons.person_outline,
            title: '账号',
            subtitle: state.user?.account ?? '未登录',
            trailingText: '进入',
            onTap: () => _push(context, state, () => _AccountSettingsPage(state: state)),
          ),
          const SizedBox(height: 4),
          WearTile(
            icon: Icons.info_outline,
            title: '关于',
            subtitle: 'v0.1.0-next.5 · AGPL-3.0',
            trailingText: '查看',
            onTap: () => _push(context, state, () => const AboutPage()),
          ),
          const SizedBox(height: 4),
          WearTile(
            icon: Icons.school_outlined,
            title: '使用教程',
            trailingText: '查看',
            onTap: () => _push(context, state, () => OnboardingPage(state: state, replay: true)),
          ),
          const SizedBox(height: 10),
        ],
      ),
    );
  }

  static Future<void> _push(BuildContext context, AppState state, Widget Function() builder) async {
    // 推入路由不随上层 rebuild 刷新：统一包 RebuildOnState。
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RebuildOnState(listenable: state, builder: builder),
      ),
    );
  }
}

/// 子页通用骨架：标题 + 返回。
class _SubPage extends StatelessWidget {
  const _SubPage({required this.title, required this.subtitle, required this.child});

  final String title;
  final String? subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final bool round = WearShape.roundOf(context);
    return WearPage(
      title: title,
      subtitle: subtitle,
      leading: IconButton(
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
        iconSize: round ? 15 : 17,
        icon: const Icon(Icons.arrow_back_ios_new),
        onPressed: () => Navigator.of(context).pop(),
      ),
      child: child,
    );
  }
}

// ---------------------------------------------------------------------------
// 远程主机
// ---------------------------------------------------------------------------

class _HostSettingsPage extends StatelessWidget {
  const _HostSettingsPage({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final RemoteHost? host = state.host;
    return _SubPage(
      title: '远程主机',
      subtitle: host == null ? '未连接' : host.name,
      child: ListView(
        padding: EdgeInsets.zero,
        children: <Widget>[
          WearTile(
            icon: Icons.computer,
            title: '当前主机',
            subtitle: host == null ? '未连接' : '${host.name} · ${host.fingerprint ?? '无指纹'}',
            trailingText: host == null ? null : '已连接',
          ),
          const SizedBox(height: 4),
          WearTile(
            icon: Icons.link_off,
            title: '手动断开连接',
                        accent: host != null,
            onTap: host == null
                ? null
                : () async {
                    await state.disconnect();
                    if (context.mounted) Navigator.of(context).pop();
                  },
          ),
          const SizedBox(height: 4),
          WearTile(
            icon: Icons.logout,
            title: '退出时断开连接',
                        trailingText: state.disconnectOnExit ? '开' : '关',
            accent: state.disconnectOnExit,
            onTap: () => state.setDisconnectOnExit(!state.disconnectOnExit),
          ),
          const SizedBox(height: 8),
          _section(context, '账号与设备'),
          WearTile(
            icon: Icons.dns_outlined,
            title: '服务器地址',
            subtitle: state.serverUrl,
            onTap: () async {
              final String? value = await _editText(context, title: '服务器地址', initial: state.serverUrl);
              if (value != null && value.trim().isNotEmpty) {
                await state.setServerUrl(value.trim());
              }
            },
          ),
          const SizedBox(height: 4),
          WearTile(
            icon: Icons.badge_outlined,
            title: '设备名',
            subtitle: state.deviceName,
            onTap: () async {
              final String? value = await _editText(context, title: '设备名', initial: state.deviceName);
              if (value != null && value.trim().isNotEmpty) {
                await state.setDeviceName(value.trim());
              }
            },
          ),
          if (host != null) ...<Widget>[
            const SizedBox(height: 8),
            _section(context, '危险操作'),
            WearTile(
              icon: Icons.key_off_outlined,
              title: '忘记主机密钥',
                            onTap: () async {
                final bool? ok = await showDialog<bool>(
                  context: context,
                  builder: (BuildContext dialogContext) => AlertDialog(
                    title: const Text('忘记主机密钥？', style: TextStyle(fontSize: 12)),
                    content: const Text('之后需要重新确认这台主机。', style: TextStyle(fontSize: 10.5)),
                    actions: <Widget>[
                      TextButton(
                        onPressed: () => Navigator.of(dialogContext).pop(false),
                        child: const Text('取消', style: TextStyle(fontSize: 11)),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.of(dialogContext).pop(true),
                        child: const Text('忘记', style: TextStyle(fontSize: 11)),
                      ),
                    ],
                  ),
                );
                if (ok != true) return;
                await state.forgetHost(host);
                if (context.mounted) Navigator.of(context).pop();
              },
            ),
          ],
          const SizedBox(height: 10),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 外观
// ---------------------------------------------------------------------------

class _AppearanceSettingsPage extends StatelessWidget {
  const _AppearanceSettingsPage({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return _SubPage(
      title: '外观',
      subtitle: '屏幕 · 配色 · 字体 · 动画',
      child: ListView(
        padding: EdgeInsets.zero,
        children: <Widget>[
          _section(context, '屏幕'),
          WearTile(
            icon: Icons.watch_outlined,
            title: '屏幕形状',
                        trailingText: state.shape.mode.label,
            accent: true,
            onTap: () {
              final ShapeMode next = switch (state.shape.mode) {
                ShapeMode.auto => ShapeMode.round,
                ShapeMode.round => ShapeMode.square,
                ShapeMode.square => ShapeMode.auto,
              };
              state.setShapeMode(next);
            },
          ),
          const SizedBox(height: 4),
          WearTile(
            icon: Icons.palette_outlined,
            title: '配色',
                        trailingText: state.accent.label,
            onTap: () {
              final int index = dshAccents.indexWhere((AppAccent a) => a.id == state.accentId);
              final AppAccent next = dshAccents[(index + 1) % dshAccents.length];
              state.setAccent(next);
            },
          ),
          const SizedBox(height: 4),
          WearTile(
            icon: state.dark ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
            title: '深色印次',
            subtitle: state.dark ? '深海石板' : '晨雾蓝纸面',
            trailingText: state.dark ? '开' : '关',
            onTap: () => state.setDark(!state.dark),
          ),
          const SizedBox(height: 8),
          _section(context, '字号与尺寸'),
          WearTile(
            icon: Icons.format_size,
            title: '字体大小',
                        trailingText: '${state.textScale.toStringAsFixed(2)}x',
            onTap: () {
              const List<double> steps = <double>[0.85, 1.0, 1.15, 1.3];
              final int i = steps.indexWhere((double v) => (v - state.textScale).abs() < 0.01);
              state.setTextScale(steps[(i + 1) % steps.length]);
            },
          ),
          const SizedBox(height: 4),
          WearTile(
            icon: Icons.aspect_ratio,
            title: '元素尺寸',
                        trailingText: '${state.uiScale.toStringAsFixed(2)}x',
            onTap: () {
              const List<double> steps = <double>[0.9, 1.0, 1.15];
              final int i = steps.indexWhere((double v) => (v - state.uiScale).abs() < 0.01);
              state.setUiScale(steps[(i + 1) % steps.length]);
            },
          ),
          const SizedBox(height: 8),
          _section(context, '动效与输出'),
          WearTile(
            icon: Icons.animation,
            title: '界面动画',
                        trailingText: state.animationsEnabled ? '开' : '关',
            accent: state.animationsEnabled,
            onTap: () => state.setAnimations(!state.animationsEnabled),
          ),
          const SizedBox(height: 4),
          WearTile(
            icon: Icons.stream,
            title: '流式输出',
                        trailingText: state.streamingEnabled ? '开' : '关',
            accent: state.streamingEnabled,
            onTap: () => state.setStreaming(!state.streamingEnabled),
          ),
          const SizedBox(height: 4),
          WearTile(
            icon: Icons.image_outlined,
            title: '显示会话图片',
            trailingText: state.showSessionImages ? '开' : '关',
            accent: state.showSessionImages,
            onTap: () => state.setShowSessionImages(!state.showSessionImages),
          ),
          const SizedBox(height: 4),
          WearTile(
            icon: Icons.unfold_more,
            title: '图片默认展开',
            trailingText: state.imagesExpandedByDefault ? '展开' : '折叠',
            accent: state.imagesExpandedByDefault,
            onTap: () => state.setImagesExpandedByDefault(!state.imagesExpandedByDefault),
          ),
          const SizedBox(height: 10),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 震动反馈（68：从外观页拆出来的独立页）
// ---------------------------------------------------------------------------

class _HapticsSettingsPage extends StatelessWidget {
  const _HapticsSettingsPage({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return _SubPage(
      title: '震动反馈',
      subtitle: '${state.hapticsEnabled ? '开' : '关'} · 强度 ${state.hapticStrength.label}',
      child: ListView(
        padding: EdgeInsets.zero,
        children: <Widget>[
          WearTile(
            icon: Icons.vibration,
            title: '震动反馈',
            trailingText: state.hapticsEnabled ? '开' : '关',
            accent: state.hapticsEnabled,
            onTap: () => state.setHaptics(!state.hapticsEnabled),
          ),
          const SizedBox(height: 4),
          WearTile(
            icon: Icons.tune,
            title: '震动强度',
            trailingText: state.hapticStrength.label,
            onTap: () {
              const List<HapticStrength> all = HapticStrength.values;
              final int i = all.indexOf(state.hapticStrength);
              state.setHapticStrength(all[(i + 1) % all.length]);
            },
          ),
          const SizedBox(height: 8),
          _section(context, '事件'),
          for (final HapticEvent e in HapticEvent.values) ...<Widget>[
            const SizedBox(height: 4),
            WearTile(
              icon: _hapticEventIcon(e),
              title: '震动 · ${e.label}',
              trailingText: state.hapticEventEnabled(e) ? '开' : '关',
              accent: state.hapticEventEnabled(e),
              onTap: () => state.setHapticEvent(e, !state.hapticEventEnabled(e)),
            ),
          ],
          const SizedBox(height: 10),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 翻译
// ---------------------------------------------------------------------------

class _TranslateSettingsPage extends StatelessWidget {
  const _TranslateSettingsPage({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return _SubPage(
      title: '翻译',
      subtitle: state.translatePreferred.label,
      child: ListView(
        padding: EdgeInsets.zero,
        children: <Widget>[
          _section(context, '翻译服务'),
          WearTile(
            icon: Icons.translate,
            title: '优先翻译',
                        trailingText: state.translatePreferred.label,
            accent: true,
            onTap: () {
              const List<TranslateProvider> all = TranslateProvider.values;
              final int i = all.indexOf(state.translatePreferred);
              state.setTranslatePreferred(all[(i + 1) % all.length]);
            },
          ),
          const SizedBox(height: 4),
          WearTile(
            icon: Icons.computer,
            title: '翻译引擎',
            subtitle: state.hostTranslateEnabled
                ? (state.hostDeepSeekLoggedIn ? '宿主（电脑）· 已登录 DeepSeek 账号' : '宿主（电脑）· 用电脑上的翻译服务')
                : '本机（手表直接调翻译接口）',
            trailingText: state.hostTranslateEnabled ? '宿主' : '本机',
            accent: state.hostTranslateEnabled,
            onTap: () => state.setHostTranslate(!state.hostTranslateEnabled),
          ),
          const SizedBox(height: 8),
          _section(context, 'DeepSeek 账号'),
          WearTile(
            icon: Icons.account_circle_outlined,
            title: 'DeepSeek 账号（宿主网页登录）',
            subtitle: !state.hostTranslateEnabled
                ? '开启宿主翻译后显示宿主账号状态'
                : (state.hostTranslateError != null
                    ? '查询失败：${state.hostTranslateError}'
                    : (state.hostDeepSeekLoggedIn
                        ? '宿主已登录 DeepSeek 账号（deepseek-account）'
                        : (state.hostProviders.isEmpty ? '宿主未提供翻译服务' : '宿主未登录 DeepSeek 账号'))),
            trailingText: state.hostDeepSeekLoggedIn ? '已登录' : '刷新',
            accent: state.hostDeepSeekLoggedIn,
            onTap: () async {
              await state.loadHostTranslation();
              if (!context.mounted) return;
              if (!state.hostDeepSeekLoggedIn) {
                await _showHostLoginHelp(context, state);
              }
            },
          ),
          const SizedBox(height: 4),
          WearTile(
            icon: Icons.login,
            title: 'DeepSeek 登录',
            subtitle: state.deepSeekLoggedIn ? '已登录 ${state.deepSeekKeyMasked}' : '未登录',
            trailingText: state.deepSeekLoggedIn ? '已登录' : '未登录',
            onTap: () async {
              if (state.deepSeekLoggedIn) {
                final bool? out = await showDialog<bool>(
                  context: context,
                  builder: (BuildContext dialogContext) => AlertDialog(
                    title: const Text('DeepSeek 已登录', style: TextStyle(fontSize: 13)),
                    actions: <Widget>[
                      TextButton(
                        onPressed: () => Navigator.of(dialogContext).pop(false),
                        child: const Text('取消', style: TextStyle(fontSize: 11)),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.of(dialogContext).pop(true),
                        child: const Text('退出登录', style: TextStyle(fontSize: 11)),
                      ),
                    ],
                  ),
                );
                if (out == true) await state.logoutDeepSeek();
                return;
              }
              final String? value = await _editText(context, title: 'DeepSeek API Key', initial: '');
              if (value == null || value.trim().isEmpty) return;
              final bool ok = await state.loginDeepSeek(value.trim());
              if (!context.mounted) return;
              await showDialog<void>(
                context: context,
                builder: (BuildContext dialogContext) => AlertDialog(
                  content: Text(
                    ok ? 'DeepSeek 登录成功' : '登录失败：Key 无效或网络不通',
                    style: const TextStyle(fontSize: 11),
                  ),
                  actions: <Widget>[
                    TextButton(
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      child: const Text('好', style: TextStyle(fontSize: 11)),
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 8),
          _section(context, '微软翻译'),
          WearTile(
            icon: Icons.key_outlined,
            title: '微软翻译密钥',
            subtitle: state.microsoftKey.isEmpty ? '未设置' : '已设置',
            trailingText: state.microsoftKey.isEmpty ? '未设置' : '已设置',
            onTap: () async {
              final String? value = await _editText(context, title: '微软翻译密钥', initial: state.microsoftKey);
              if (value != null) await state.setMicrosoftKey(value.trim());
            },
          ),
          const SizedBox(height: 4),
          WearTile(
            icon: Icons.public,
            title: '微软区域',
            subtitle: state.microsoftRegion.isEmpty ? '未设置' : state.microsoftRegion,
            onTap: () async {
              final String? value = await _editText(context, title: '微软区域', initial: state.microsoftRegion);
              if (value != null) await state.setMicrosoftRegion(value.trim());
            },
          ),
          const SizedBox(height: 10),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 连接与网络
// ---------------------------------------------------------------------------

class _NetworkSettingsPage extends StatelessWidget {
  const _NetworkSettingsPage({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final RemoteConnectionState? connection = state.connection;
    // 走中继且有直连回落记录时，把原因（直连超时 / TURN 超时…）一起显示出来。
    final String linkText = connection == null
        ? '未连接'
        : '${connection.phase.name} · ${connection.transport ?? 'control'}'
            '${connection.phase == RemoteConnectionPhase.connected && connection.transport == 'relay' && state.directFallbackLabel != null ? '（${state.directFallbackLabel}）' : ''}';
    return _SubPage(
      title: '连接与网络',
      subtitle: linkText,
      child: ListView(
        padding: EdgeInsets.zero,
        children: <Widget>[
          _section(context, '链路'),
          WearTile(
            icon: Icons.speed_outlined,
            title: '链路',
            subtitle: linkText,
            trailingText: state.approvals.isEmpty ? null : '${state.approvals.length} 待批',
          ),
          const SizedBox(height: 4),
          WearTile(
            icon: Icons.bolt_outlined,
            title: '直连（局域网 / P2P）',
            subtitle: state.directEnabled ? '优先直连，失败自动切中继' : '仅中继，不尝试直连',
            trailingText: state.directEnabled ? '开' : '关',
            accent: state.directEnabled,
            onTap: () => state.setDirect(!state.directEnabled),
          ),
          const SizedBox(height: 4),
          WearTile(
            icon: Icons.lan_outlined,
            title: '直连地址（虚拟局域网）',
            subtitle: state.directHost.isEmpty ? '未设置 · 自动' : state.directHost,
            trailingText: state.directHost.isEmpty ? '设置' : '改',
            accent: state.directHost.isNotEmpty,
            onTap: () async {
              final String? value = await _editText(context, title: '主机虚拟局域网 IP', initial: state.directHost);
              if (value == null || !context.mounted) return;
              final String trimmed = value.trim();
              if (trimmed.isNotEmpty && !_isIpv4(trimmed)) {
                await showRoundNotice(context, title: '地址无效', message: '请输入 IPv4 地址，例如 100.64.0.1');
                return;
              }
              await state.setDirectHost(trimmed);
            },
          ),
          const SizedBox(height: 4),
          WearTile(
            icon: Icons.swap_horiz,
            title: '下载传输',
            subtitle: state.downloadDirect ? '优先直连' : '中继',
            trailingText: state.downloadDirect ? '直连' : '中继',
            accent: state.downloadDirect,
            onTap: () => state.setDownloadDirect(!state.downloadDirect),
          ),
          const SizedBox(height: 4),
          WearTile(
            icon: Icons.battery_alert_outlined,
            title: '后台保活',
            subtitle: state.keepAlive ? '耗电高' : null,
            trailingText: state.keepAlive ? '开' : '关',
            accent: state.keepAlive,
            onTap: () async {
              if (state.keepAlive) {
                await state.setKeepAlive(false);
                return;
              }
              final bool? ok = await showDialog<bool>(
                context: context,
                builder: (BuildContext dialogContext) => AlertDialog(
                  title: const Text('开启后台保活？', style: TextStyle(fontSize: 12)),
                  content: const Text(
                    '开启后耗电会明显增加，是否继续？',
                    style: TextStyle(fontSize: 10.5, height: 1.35),
                  ),
                  actions: <Widget>[
                    TextButton(
                      onPressed: () => Navigator.of(dialogContext).pop(false),
                      child: const Text('取消', style: TextStyle(fontSize: 11)),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.of(dialogContext).pop(true),
                      child: const Text('开启', style: TextStyle(fontSize: 11)),
                    ),
                  ],
                ),
              );
              if (ok == true) await state.setKeepAlive(true);
            },
          ),
          const SizedBox(height: 4),
          WearTile(
            icon: Icons.verified_user_outlined,
            title: '保活权限',
            subtitle: '通知 · 电池优化 · 无障碍 · 自启动',
            trailingText: '检查',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const KeepAlivePermissionsPage()),
            ),
          ),
          const SizedBox(height: 8),
          _section(context, '诊断'),
          WearTile(
            icon: Icons.bug_report_outlined,
            title: '崩溃日志',
            subtitle: CrashReporter.device.display,
            trailingText: '查看',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const CrashPage()),
            ),
          ),
          if (state.freshError != null) ...<Widget>[
            const SizedBox(height: 4),
            WearTile(
              icon: Icons.error_outline,
              title: '最近错误',
              subtitle: state.freshError,
            ),
          ],
          const SizedBox(height: 10),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 账号
// ---------------------------------------------------------------------------

class _AccountSettingsPage extends StatelessWidget {
  const _AccountSettingsPage({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return _SubPage(
      title: '账号',
      subtitle: state.user?.account ?? '未登录',
      child: ListView(
        padding: EdgeInsets.zero,
        children: <Widget>[
          WearTile(
            icon: Icons.person_outline,
            title: state.user?.account ?? '未登录',
            subtitle: state.user?.provider ?? '',
            trailingText: '退出',
            onTap: () async {
              final bool? confirmed = await showDialog<bool>(
                context: context,
                builder: (BuildContext dialogContext) => AlertDialog(
                  title: const Text('退出账号？', style: TextStyle(fontSize: 14)),
                  content: const Text(
                    '会断开当前主机，并在服务器上吊销本设备。',
                    style: TextStyle(fontSize: 10.5),
                  ),
                  actions: <Widget>[
                    TextButton(
                      onPressed: () => Navigator.of(dialogContext).pop(false),
                      child: const Text('取消', style: TextStyle(fontSize: 11)),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.of(dialogContext).pop(true),
                      child: const Text('退出', style: TextStyle(fontSize: 11)),
                    ),
                  ],
                ),
              );
              if (confirmed != true) return;
              await state.signOut();
              if (context.mounted) {
                Navigator.of(context).pop();
              }
            },
          ),
          const SizedBox(height: 10),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 公共
// ---------------------------------------------------------------------------

Widget _section(BuildContext context, String title) {
  final DshColors colors = DshColors.of(context);
  return Padding(
    padding: const EdgeInsets.only(left: 4, bottom: 4, top: 2),
    child: Text(
      title,
      style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w600, letterSpacing: 0.6, color: colors.textTertiary),
    ),
  );
}

/// 震动事件对应的小图标。
IconData _hapticEventIcon(HapticEvent e) => switch (e) {
      HapticEvent.output => Icons.notes,
      HapticEvent.reasoning => Icons.psychology_outlined,
      HapticEvent.toolOk => Icons.task_alt,
      HapticEvent.toolFail => Icons.error_outline,
      HapticEvent.question => Icons.help_outline,
      HapticEvent.approval => Icons.verified_user_outlined,
    };

/// 宿主未登录 DeepSeek 账号时的指引。
Future<void> _showHostLoginHelp(BuildContext context, AppState state) async {
  await showDialog<void>(
    context: context,
    builder: (BuildContext dialogContext) => AlertDialog(
      title: const Text('DeepSeek 网页登录', style: TextStyle(fontSize: 12)),
      content: Text(
        state.hostTranslateError != null
            ? '查询宿主翻译服务失败：${state.hostTranslateError}'
            : '在电脑上打开 DSH 网页版 → 设置 → 账号 → 登录 DeepSeek（网页授权）。\n完成后回到手表这里点「刷新」，即可用宿主登录的 DeepSeek 账号翻译，手表无需填 API Key。',
        style: const TextStyle(fontSize: 10.5, height: 1.35),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('知道了', style: TextStyle(fontSize: 11)),
        ),
      ],
    ),
  );
}

/// 严格的 IPv4 点分十进制校验（直连地址输入用）。
bool _isIpv4(String value) {
  final List<String> parts = value.split('.');
  if (parts.length != 4) return false;
  for (final String p in parts) {
    if (p.isEmpty || p.length > 3) return false;
    if (!RegExp(r'^\d+$').hasMatch(p)) return false;
    final int? n = int.tryParse(p);
    if (n == null || n < 0 || n > 255) return false;
  }
  return true;
}

Future<String?> _editText(
  BuildContext context, {
  required String title,
  required String initial,
}) async {
  final String? value = await Navigator.of(context).push<String>(
    MaterialPageRoute<String>(
      builder: (_) => TextEditPage(hint: title, initial: initial),
    ),
  );
  return value;
}
