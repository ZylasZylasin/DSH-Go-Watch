import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// 屏幕形状档位：自动跟随手表，或强制圆形 / 方形。
enum ShapeMode { auto, round, square }

extension ShapeModeLabel on ShapeMode {
  String get label => switch (this) {
        ShapeMode.auto => '自动',
        ShapeMode.round => '圆形',
        ShapeMode.square => '方形',
      };

  String get wire => name;

  static ShapeMode parse(String? value) => switch (value) {
        'round' => ShapeMode.round,
        'square' => ShapeMode.square,
        _ => ShapeMode.auto,
      };
}

class ShapeController extends ChangeNotifier {
  ShapeController(ShapeMode mode, {required this.deviceIsRound}) : _mode = mode;

  static const MethodChannel _channel = MethodChannel('ai.dshgo.wear_remote/shape');

  final bool deviceIsRound;

  ShapeMode _mode;
  ShapeMode get mode => _mode;

  /// 实际生效的形状：自动档跟随手表屏幕（Wear OS 的 `isScreenRound`）。
  bool get isRound => switch (_mode) {
        ShapeMode.auto => deviceIsRound,
        ShapeMode.round => true,
        ShapeMode.square => false,
      };

  void setMode(ShapeMode mode) {
    if (mode == _mode) return;
    _mode = mode;
    notifyListeners();
  }

  /// 手表是圆屏还是方屏。原生侧读 `Configuration.isScreenRound`，
  /// 拿不到就当方屏（手机 / 折叠屏）。
  static Future<bool> detectRound() async {
    try {
      return await _channel.invokeMethod<bool>('isRound') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}

class WearShape extends InheritedNotifier<ShapeController> {
  const WearShape({
    super.key,
    required ShapeController controller,
    required super.child,
  }) : super(notifier: controller);

  static ShapeController of(BuildContext context) {
    final WearShape? scope = context.dependOnInheritedWidgetOfExactType<WearShape>();
    assert(scope?.notifier != null, 'WearShape 未挂载');
    return scope!.notifier!;
  }

  static bool roundOf(BuildContext context) => of(context).isRound;
}
