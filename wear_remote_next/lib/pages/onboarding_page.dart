import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../theme/dsh_theme.dart';
import '../wear/shape.dart';
import '../wear/shell.dart';

class _TutorialStep {
  const _TutorialStep(this.icon, this.title, this.body);

  final IconData icon;
  final String title;
  final String body;
}

const List<_TutorialStep> _steps = <_TutorialStep>[
  _TutorialStep(
    Icons.watch_outlined,
    '远程主机模式',
    '手表只保留远程主机功能：连接电脑上的 DSH，查看会话、发送消息、审批工具调用。',
  ),
  _TutorialStep(
    Icons.qr_code_2,
    '登录',
    '在「连接主机」页开始登录：手机扫手表上的二维码，或打开手表显示的局域网地址（http://手表IP:8730），也可以直接用手表浏览器登录。',
  ),
  _TutorialStep(
    Icons.computer,
    '添加电脑',
    '设置 → 添加电脑：手机扫码打开网页，拍摄电脑上 DSH 远程插件的配对二维码，把手表上出现的 8 位码输入电脑即可。',
  ),
  _TutorialStep(
    Icons.chat_bubble_outline,
    '会话与模型',
    '会话页可发消息、选模型与思考强度、切换权限预设、查看工作区文件；深度思考流式显示，结束后自动折叠。',
  ),
  _TutorialStep(
    Icons.battery_charging_full,
    '后台保活',
    '设置 → 连接与网络 → 后台保活可保持连接，耗电会增加；「保活权限」页可逐项开启通知、电池优化豁免、无障碍等系统授权。',
  ),
];

/// 首次进入软件的教程（也可从设置里重新查看）。
class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key, required this.state, this.replay = false});

  final AppState state;

  /// 从设置重新查看：结束时只返回，不改首次标记。
  final bool replay;

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  final PageController _controller = PageController();
  int _index = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    if (!widget.replay) {
      await widget.state.completeOnboarding();
    } else if (mounted) {
      Navigator.of(context).pop();
    }
  }

  void _next() {
    if (_index >= _steps.length - 1) {
      _finish();
      return;
    }
    _controller.nextPage(duration: const Duration(milliseconds: 220), curve: Curves.easeOut);
  }

  @override
  Widget build(BuildContext context) {
    final bool round = WearShape.roundOf(context);
    final ThemeData theme = Theme.of(context);
    final DshColors colors = DshColors.of(context);
    final bool last = _index >= _steps.length - 1;

    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      body: SafeArea(
        child: WearShell(
          child: Column(
            children: <Widget>[
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: <Widget>[
                  TextButton(
                    onPressed: _finish,
                    style: TextButton.styleFrom(
                      minimumSize: Size.zero,
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(widget.replay ? '关闭' : '跳过', style: TextStyle(fontSize: round ? 9 : 10, color: colors.textTertiary)),
                  ),
                ],
              ),
              Expanded(
                child: PageView.builder(
                  controller: _controller,
                  itemCount: _steps.length,
                  onPageChanged: (int i) => setState(() => _index = i),
                  itemBuilder: (BuildContext context, int i) {
                    final _TutorialStep step = _steps[i];
                    return SingleChildScrollView(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          Icon(step.icon, size: round ? 26 : 30, color: theme.colorScheme.primary),
                          const SizedBox(height: 6),
                          Text(
                            step.title,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: round ? 12 : 13,
                              fontWeight: FontWeight.w600,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            step.body,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: round ? 9.5 : 10.5,
                              height: 1.4,
                              color: colors.textTertiary,
                            ),
                          ),
                          const SizedBox(height: 8),
                        ],
                      ),
                    );
                  },
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  for (int i = 0; i < _steps.length; i++)
                    Container(
                      width: i == _index ? 10 : 4,
                      height: 4,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(
                        color: i == _index ? theme.colorScheme.primary : theme.colorScheme.outlineVariant,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _next,
                  style: FilledButton.styleFrom(
                    minimumSize: Size.zero,
                    padding: EdgeInsets.symmetric(vertical: round ? 6 : 8),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    textStyle: TextStyle(fontSize: round ? 10 : 11, fontWeight: FontWeight.w600),
                  ),
                  child: Text(last ? '开始使用' : '下一步'),
                ),
              ),
              const SizedBox(height: 2),
            ],
          ),
        ),
      ),
    );
  }
}
