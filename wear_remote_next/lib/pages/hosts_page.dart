import 'package:flutter/material.dart';
import 'package:dsh_remote/dsh_remote.dart';

import '../state/app_state.dart';
import '../theme/dsh_theme.dart';
import '../wear/shape.dart';
import '../wear/shell.dart';
import 'settings_page.dart';

class HostsPage extends StatelessWidget {
  const HostsPage({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final bool round = WearShape.roundOf(context);
    final DshColors colors = DshColors.of(context);
    final bool connecting = state.phase == RemotePhase.connecting;

    return WearPage(
      title: '远程主机',
      subtitle: state.hosts.isEmpty ? '没有发现主机' : '${state.hosts.length} 台 · ${state.user?.account ?? ''}',
      trailing: <Widget>[
        IconButton(
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
          iconSize: round ? 15 : 17,
          icon: const Icon(Icons.refresh),
          onPressed: () => state.refreshHosts(),
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
          iconSize: round ? 15 : 17,
          icon: const Icon(Icons.settings_outlined),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => SettingsPage(state: state)),
          ),
        ),
      ],
      child: state.hosts.isEmpty
          ? Center(
              child: Text(
                '未发现主机，请在电脑端安装并登录 ds-harness-remote。',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: round ? 10 : 11, color: colors.textTertiary, height: 1.4),
              ),
            )
          : ListView.separated(
              padding: EdgeInsets.zero,
              itemCount: state.hosts.length,
              separatorBuilder: (_, __) => const SizedBox(height: 5),
              itemBuilder: (BuildContext context, int index) {
                final RemoteHost host = state.hosts[index];
                final bool busy = connecting && state.host?.id == host.id;
                final bool connected = state.phase == RemotePhase.ready && state.host?.id == host.id;
                return WearTile(
                  title: host.name,
                  subtitle: <String>[
                    host.online ? '在线' : '离线',
                    if (host.platform.isNotEmpty) host.platform,
                    if (host.harnessVersion != null) 'DSH ${host.harnessVersion}',
                    if (host.fingerprint != null) host.fingerprint!,
                  ].join(' · '),
                  trailingText: busy ? '连接中' : (connected ? '已连接' : (host.trust == RemoteHostTrust.pinned ? '已信任' : null)),
                  accent: host.online || connected,
                  icon: host.online ? Icons.computer : Icons.computer_outlined,
                  // 离线也允许点：可能是 Server 描述过期，点一下重试；真离线会返回 HOST_OFFLINE。
                  onTap: busy
                      ? null
                      : (connected ? () => state.closeHostList() : () => state.connect(host)),
                );
              },
            ),
    );
  }
}
