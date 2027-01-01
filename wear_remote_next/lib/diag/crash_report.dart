import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 设备与崩溃现场的采集：机型、Android 版本、时间、Dart/Java 堆栈、最近 logcat。
/// 桌面/其他平台上通道不存在，所有方法都失败关闭，不抛异常。
class DeviceInfo {
  const DeviceInfo({
    this.manufacturer = '未知',
    this.model = '未知',
    this.release = '未知',
    this.sdk = 0,
    this.isRound = false,
    this.appVersion = '',
  });

  final String manufacturer;
  final String model;
  final String release;
  final int sdk;
  final bool isRound;
  final String appVersion;

  String get display => '$manufacturer $model · Android $release (API $sdk)';
  String get shape => isRound ? '圆形' : '方形';
}

class CrashReport {
  const CrashReport({required this.text, required this.at});

  final String text;
  final DateTime at;
}

class CrashReporter {
  static const MethodChannel _channel = MethodChannel('ai.dshgo.wear_remote/diag');
  static const SimpleDateFormatLike _fmt = SimpleDateFormatLike();

  static DeviceInfo _cache = const DeviceInfo();
  static DeviceInfo get device => _cache;

  static Future<DeviceInfo> loadDeviceInfo() async {
    try {
      final Map<String, Object?>? raw = await _channel.invokeMapMethod<String, Object?>('deviceInfo');
      if (raw != null) {
        _cache = DeviceInfo(
          manufacturer: '${raw['manufacturer'] ?? '未知'}',
          model: '${raw['model'] ?? '未知'}',
          release: '${raw['release'] ?? '未知'}',
          sdk: (raw['sdk'] as num?)?.toInt() ?? 0,
          isRound: raw['isRound'] == true,
          appVersion: '${raw['appVersion'] ?? ''}',
        );
      }
    } on Object {
      // 通道不可用时保留默认值
    }
    return _cache;
  }

  /// 上次崩溃是否留了报告（冷启动时读）。
  static Future<CrashReport?> readLast() async {
    try {
      final String? text = await _channel.invokeMethod<String>('readLastCrash');
      if (text == null || text.trim().isEmpty) return null;
      return CrashReport(text: text, at: DateTime.now());
    } on Object {
      return null;
    }
  }

  static Future<void> clearLast() async {
    try {
      await _channel.invokeMethod<void>('clearLastCrash');
    } on Object {
      // 忽略
    }
  }

  /// Dart 侧未捕获异常：拼一段可复制的报告写盘，下次打开能看到。
  static Future<void> saveDart(Object error, StackTrace? stack, {String kind = 'Dart 未捕获异常'}) async {
    await loadDeviceInfo();
    final String body = <String>[
      '时间: ${_fmt.stamp(DateTime.now())}',
      '设备: ${_cache.display}',
      '屏幕: ${_cache.shape}',
      'App: ${_cache.appVersion}',
      '类型: $kind',
      '',
      '$error',
      if (stack != null) ...<String>['', '$stack'],
    ].join('\n');
    try {
      await _channel.invokeMethod<void>('writeDartCrash', <String, Object?>{'text': body});
    } on Object {
      // 写盘失败也不能再抛
    }
    if (kDebugMode) debugPrint(body);
  }

  static Future<String> logcat() async {
    try {
      return await _channel.invokeMethod<String>('logcat') ?? '';
    } on Object {
      return '';
    }
  }

  /// 储存管理用：设备剩余/总空间、应用目录占用（原生 StatFs）。
  static Future<Map<String, Object?>> storeInfo() async {
    try {
      final Map<String, Object?>? raw = await _channel.invokeMapMethod<String, Object?>('storageInfo');
      return raw ?? <String, Object?>{};
    } on Object {
      return <String, Object?>{};
    }
  }

  /// 删除崩溃记录文件。
  static Future<void> clearCrashFile() async {
    try {
      await _channel.invokeMethod<void>('clearLastCrash');
    } on Object {
      // 忽略
    }
  }

  /// 给「复制」按钮用的完整文本：设备 + 时间 + 崩溃原文 + 最近 logcat。
  static Future<String> composeForCopy({String? stored}) async {
    await loadDeviceInfo();
    final String crash = stored ?? await _channel.invokeMethod<String>('readLastCrash') ?? '（没有记录到崩溃）';
    final String logs = await logcat();
    return <String>[
      '===== DSH Go Watch 诊断报告 =====',
      '生成时间: ${_fmt.stamp(DateTime.now())}',
      '设备: ${_cache.display}',
      '屏幕: ${_cache.shape}',
      'App: ${_cache.appVersion}',
      '----- 崩溃记录 -----',
      crash.trim().isEmpty ? '（空）' : crash.trim(),
      '----- 最近 logcat -----',
      logs.trim().isEmpty ? '（取不到）' : logs.trim(),
      '===== 报告结束 =====',
    ].join('\n');
  }
}

/// 避免引入 intl：固定 yyyy-MM-dd HH:mm:ss。
class SimpleDateFormatLike {
  const SimpleDateFormatLike();

  String stamp(DateTime time) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${time.year}-${two(time.month)}-${two(time.day)} '
        '${two(time.hour)}:${two(time.minute)}:${two(time.second)}';
  }
}
