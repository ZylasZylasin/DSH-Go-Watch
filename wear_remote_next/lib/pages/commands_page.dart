import 'dart:async';

import 'package:dsh_remote/dsh_remote.dart';
import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../theme/dsh_theme.dart';
import '../wear/round_menu.dart';
import '../wear/shape.dart';
import '../wear/shell.dart';
import 'prompt_page.dart';

/// 一键指令：列出 Host 注册的 slash 指令（如 /compact 压缩上下文），点一下执行。
class CommandsPage extends StatefulWidget {
  const CommandsPage({super.key, required this.state, required this.sessionId});

  final AppState state;
  final String sessionId;

  @override
  State<CommandsPage> createState() => _CommandsPageState();
}

class _CommandsPageState extends State<CommandsPage> {
  static const List<SessionCommand> _fallback = <SessionCommand>[
    SessionCommand(name: 'compact', description: '压缩上下文'),
  ];

  List<SessionCommand> _commands = const <SessionCommand>[];
  bool _loading = true;
  String? _running;
  Timer? _tick;
  int _elapsedSec = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  void _startTicker() {
    _elapsedSec = 0;
    _tick?.cancel();
    _tick = Timer.periodic(const Duration(seconds: 1), (Timer _) {
      if (!mounted || _running == null) return;
      setState(() => _elapsedSec++);
    });
  }

  static String _fmt(int sec) {
    final int m = sec ~/ 60;
    final int r = sec % 60;
    return m > 0 ? '$m 分 ${r.toString().padLeft(2, '0')} 秒' : '$r 秒';
  }

  Future<void> _load() async {
    final List<SessionCommand> list = await widget.state.loadSessionCommands(widget.sessionId);
    if (!mounted) return;
    setState(() {
      _commands = list.isEmpty ? _fallback : list;
      _loading = false;
    });
  }

  Future<void> _run(SessionCommand cmd) async {
    if (_running != null) return;
    String arg = '';
    if (cmd.hint != null) {
      final String? value = await Navigator.of(context).push<String>(
        MaterialPageRoute<String>(builder: (_) => TextEditPage(hint: cmd.hint ?? '', initial: '')),
      );
      if (value == null) return;
      arg = value.trim();
    }
    final String line = arg.isEmpty ? '/${cmd.name}' : '/${cmd.name} $arg';
    setState(() => _running = cmd.name);
    _startTicker();
    final CommandResult? result = await widget.state.executeSessionCommand(widget.sessionId, line);
    _tick?.cancel();
    if (!mounted) return;
    setState(() => _running = null);
    final String text = result == null
        ? (widget.state.freshError ?? '执行失败')
        : ((result.text ?? '').trim().isEmpty ? (result.success ? '已执行' : '执行失败') : (result.text ?? '').trim());
    await showRoundNotice(
      context,
      title: '/${cmd.name} · ${result?.success == true ? '完成' : '失败'}',
      message: text,
    );
    if (!mounted) return;
    // 结果看完自动回到会话页，后续流式输出在那里继续看。
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final bool round = WearShape.roundOf(context);
    final DshColors colors = DshColors.of(context);
    return WearPage(
      title: '一键指令',
      subtitle: '点一下执行',
      leading: IconButton(
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
        iconSize: round ? 15 : 17,
        icon: const Icon(Icons.arrow_back_ios_new),
        onPressed: () => Navigator.of(context).pop(),
      ),
      trailing: <Widget>[
        IconButton(
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
          iconSize: round ? 15 : 17,
          icon: const Icon(Icons.refresh),
          onPressed: _loading ? null : _load,
        ),
      ],
      child: _loading
          ? const Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)))
          : ListView.separated(
              padding: EdgeInsets.zero,
              itemCount: _commands.length,
              separatorBuilder: (_, __) => const SizedBox(height: 5),
              itemBuilder: (BuildContext context, int index) {
                final SessionCommand cmd = _commands[index];
                final bool busy = _running == cmd.name;
                final String? subtitle = busy
                    ? '执行中 ${_fmt(_elapsedSec)}${cmd.name == 'compact' ? ' · 压缩上下文可能需要几分钟' : ''}'
                    : (cmd.description.isEmpty ? null : cmd.description);
                return WearTile(
                  icon: busy ? Icons.autorenew : (cmd.name == 'compact' ? Icons.compress : Icons.terminal),
                  title: '/${cmd.name}',
                  subtitle: subtitle,
                  accent: busy,
                  trailingText: busy ? '$_fmt(_elapsedSec)' : null,
                  onTap: _running != null ? null : () => _run(cmd),
                );
              },
            ),
    );
  }
}
