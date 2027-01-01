import 'package:flutter/services.dart';

/// 后台保活：原生前台服务 + WifiLock（耗电明显增加，默认关闭）。
class KeepAliveBridge {
  KeepAliveBridge._();

  static const MethodChannel _channel = MethodChannel('ai.dshgo.wear_remote/diag');

  static Future<bool> set(bool on) async {
    try {
      final bool? ok = await _channel.invokeMethod<bool>('setKeepAlive', <String, Object?>{'on': on});
      return ok == true;
    } on Object {
      return false;
    }
  }

  /// 保活相关权限状态：通知 / 电池优化豁免 / 无障碍服务。
  static Future<Map<String, bool>> permissions() async {
    try {
      final Map<String, Object?>? raw = await _channel.invokeMapMethod<String, Object?>('keepAlivePermissions');
      return <String, bool>{
        'notification': raw?['notification'] == true,
        'battery': raw?['battery'] == true,
        'accessibility': raw?['accessibility'] == true,
      };
    } on Object {
      return <String, bool>{'notification': false, 'battery': false, 'accessibility': false};
    }
  }

  /// 打开系统授权界面：notification / battery / accessibility / autostart。
  static Future<void> open(String kind) async {
    try {
      await _channel.invokeMethod<void>('openKeepAlivePermission', <String, Object?>{'kind': kind});
    } on Object {
      // 系统界面不存在时忽略
    }
  }
}
