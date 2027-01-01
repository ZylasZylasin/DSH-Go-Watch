import 'package:flutter/material.dart';

/// 监听 [listenable] 并在每次通知时用 [builder] 重新构建页面。
/// 推入路由的页面不会因上层 rebuild 而刷新，用这个包装解决
/// 「设置页点了开关要退出重进才刷新」的问题。
class RebuildOnState extends StatefulWidget {
  const RebuildOnState({super.key, required this.listenable, required this.builder});

  final Listenable listenable;
  final Widget Function() builder;

  @override
  State<RebuildOnState> createState() => _RebuildOnStateState();
}

class _RebuildOnStateState extends State<RebuildOnState> {
  @override
  void initState() {
    super.initState();
    widget.listenable.addListener(_onChanged);
  }

  @override
  void didUpdateWidget(covariant RebuildOnState oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.listenable, widget.listenable)) {
      oldWidget.listenable.removeListener(_onChanged);
      widget.listenable.addListener(_onChanged);
      setState(() {});
    }
  }

  @override
  void dispose() {
    widget.listenable.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => widget.builder();
}
