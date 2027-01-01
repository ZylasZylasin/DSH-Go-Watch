import 'package:flutter/services.dart';

/// 震动强度三档：弱 / 中 / 强（设置里循环切换）。
enum HapticStrength { weak, medium, strong }

extension HapticStrengthX on HapticStrength {
  String get label => switch (this) {
        HapticStrength.weak => '弱',
        HapticStrength.medium => '中',
        HapticStrength.strong => '强',
      };

  String get id => name;

  /// 单次震动时长（毫秒）。
  int get durationMs => switch (this) {
        HapticStrength.weak => 12,
        HapticStrength.medium => 20,
        HapticStrength.strong => 32,
      };

  /// 振幅（1–255；设备不支持振幅控制时原生侧忽略档位）。
  int get amplitude => switch (this) {
        HapticStrength.weak => 60,
        HapticStrength.medium => 135,
        HapticStrength.strong => 255,
      };
}

HapticStrength hapticStrengthByName(String? name) => switch (name) {
      'weak' => HapticStrength.weak,
      'strong' => HapticStrength.strong,
      _ => HapticStrength.medium,
    };

/// 会触发震动的 6 类事件（设置里各自可开关）。
enum HapticEvent { output, reasoning, toolOk, toolFail, question, approval }

extension HapticEventX on HapticEvent {
  String get prefsKey => switch (this) {
        HapticEvent.output => 'wear.haptics.output',
        HapticEvent.reasoning => 'wear.haptics.reasoning',
        HapticEvent.toolOk => 'wear.haptics.toolOk',
        HapticEvent.toolFail => 'wear.haptics.toolFail',
        HapticEvent.question => 'wear.haptics.question',
        HapticEvent.approval => 'wear.haptics.approval',
      };

  String get label => switch (this) {
        HapticEvent.output => '输出',
        HapticEvent.reasoning => '思考',
        HapticEvent.toolOk => '工具成功',
        HapticEvent.toolFail => '工具失败',
        HapticEvent.question => 'AI 提问待回答',
        HapticEvent.approval => '工具审批请求',
      };
}

/// 原生震动桥：走 diag 通道的 `vibrate`；没有马达或通道不可用时静默。
class HapticsBridge {
  static const MethodChannel _channel = MethodChannel('ai.dshgo.wear_remote/diag');

  static Future<void> vibrate(HapticStrength strength) async {
    try {
      await _channel.invokeMethod<void>('vibrate', <String, Object?>{
        'durationMs': strength.durationMs,
        'amplitude': strength.amplitude,
      });
    } on Object {
      // 静默：震动只是反馈，失败不影响任何流程。
    }
  }
}
