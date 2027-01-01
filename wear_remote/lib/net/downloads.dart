import 'dart:typed_data';

import 'package:flutter/services.dart';

/// 把字节流式写入手表「下载」目录：start → append(分块) → finish / abort。
/// Android 10+ 走 MediaStore.Downloads（无需权限）；旧版走应用外部下载目录。
class DownloadSession {
  DownloadSession._(this._id);

  static const MethodChannel _channel = MethodChannel('ai.dshgo.wear_remote/diag');

  final String _id;

  static Future<DownloadSession> start(String name) async {
    final String? id = await _channel.invokeMethod<String>('startDownload', <String, Object?>{'name': name});
    if (id == null || id.isEmpty) {
      throw StateError('无法创建下载文件');
    }
    return DownloadSession._(id);
  }

  /// 追加一块数据，返回已写入的总字节数。
  Future<int> append(Uint8List data) async {
    final int? total = await _channel.invokeMethod<int>('appendDownload', <String, Object?>{
      'id': _id,
      'data': data,
    });
    return total ?? 0;
  }

  /// 完成并关闭文件，返回显示路径（如「下载/DSHGoWatch/xxx」）。
  Future<String?> finish() async {
    return _channel.invokeMethod<String>('finishDownload', <String, Object?>{'id': _id});
  }

  /// 中止并删除已写入的部分。
  Future<void> abort() async {
    try {
      await _channel.invokeMethod<void>('abortDownload', <String, Object?>{'id': _id});
    } on Object {
      // 原生侧会话可能已释放
    }
  }
}

/// 兼容旧调用：一次性保存（内部仍是分块会话）。
class Downloads {
  Downloads._();

  static const MethodChannel _channel = MethodChannel('ai.dshgo.wear_remote/diag');

  static Future<String?> save(String name, Uint8List bytes) async {
    try {
      final DownloadSession session = await DownloadSession.start(name);
      await session.append(bytes);
      return await session.finish();
    } on Object {
      return null;
    }
  }

  /// 列出已下载到「下载/DSHGoWatch」的文件（Android 10+ 走 MediaStore.Downloads）。
  static Future<List<DownloadedFile>> list() async {
    try {
      final List<Object?>? raw = await _channel.invokeListMethod<Object?>('listDownloads');
      if (raw == null) return const <DownloadedFile>[];
      return <DownloadedFile>[
        for (final Object? item in raw)
          if (item is Map)
            DownloadedFile(
              uri: item['uri'] as String?,
              name: '${item['name'] ?? ''}',
              size: (item['size'] as num?)?.toInt() ?? 0,
              date: DateTime.fromMillisecondsSinceEpoch((item['date'] as num?)?.toInt() ?? 0),
            ),
      ];
    } on Object {
      return const <DownloadedFile>[];
    }
  }

  /// 删除一个已下载文件。
  static Future<bool> delete(DownloadedFile file) async {
    try {
      final bool? ok = await _channel.invokeMethod<bool>('deleteDownload', <String, Object?>{
        'uri': file.uri,
        'name': file.name,
      });
      return ok == true;
    } on Object {
      return false;
    }
  }

  /// 用其他应用打开已下载文件（系统选择器）。
  static Future<bool> open(DownloadedFile file) async {
    try {
      final bool? ok = await _channel.invokeMethod<bool>('openDownload', <String, Object?>{
        'uri': file.uri,
        'name': file.name,
      });
      return ok == true;
    } on Object {
      return false;
    }
  }

  /// 把已下载文件分享给其他应用。
  static Future<bool> share(DownloadedFile file) async {
    try {
      final bool? ok = await _channel.invokeMethod<bool>('shareDownload', <String, Object?>{
        'uri': file.uri,
        'name': file.name,
      });
      return ok == true;
    } on Object {
      return false;
    }
  }
}

/// 已下载文件条目。
class DownloadedFile {
  const DownloadedFile({this.uri, required this.name, required this.size, required this.date});

  final String? uri;
  final String name;
  final int size;
  final DateTime date;
}
