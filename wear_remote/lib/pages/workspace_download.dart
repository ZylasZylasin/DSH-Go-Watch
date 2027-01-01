import 'dart:convert';
import 'dart:typed_data';

import 'package:dsh_remote/dsh_remote.dart';

import '../net/downloads.dart';

enum WorkspaceDownloadKind { text, binary }

/// 流式下载任务：文本按页读、图片/二进制按字节窗口读，边读边写，可随时停止。
/// 停止后原生侧会删除已写入的部分文件。
class WorkspaceDownloadTask {
  WorkspaceDownloadTask({
    required this.client,
    required this.sessionId,
    required this.path,
    required this.name,
    required this.kind,
    this.hintTotalBytes,
    this.onChanged,
  });

  final DshClient client;
  final String sessionId;
  final String path;
  final String name;
  final WorkspaceDownloadKind kind;
  final int? hintTotalBytes;
  final void Function()? onChanged;

  bool _running = false;
  bool _cancelled = false;
  int downloaded = 0;
  int? total;
  String? savedPath;
  String? error;

  bool get running => _running;
  bool get cancelled => _cancelled && !_running && savedPath == null && error == null;
  int? get totalBytes => total ?? hintTotalBytes;

  /// 进度 0..1；总大小未知时返回 null（显示不确定进度条）。
  double? get progress {
    final int? t = totalBytes;
    if (t == null || t <= 0) return null;
    final double v = downloaded / t;
    return v.clamp(0.0, 1.0);
  }

  void cancel() {
    _cancelled = true;
    onChanged?.call();
  }

  Future<void> start() async {
    if (_running) return;
    _running = true;
    _cancelled = false;
    downloaded = 0;
    total = hintTotalBytes;
    savedPath = null;
    error = null;
    onChanged?.call();
    DownloadSession? session;
    try {
      session = await DownloadSession.start(name);
      if (kind == WorkspaceDownloadKind.text) {
        await _downloadText(session);
      } else {
        await _downloadBinary(session);
      }
      if (_cancelled) {
        await session.abort();
        return;
      }
      final String? saved = await session.finish();
      if (saved == null) {
        error = '保存失败';
      } else {
        savedPath = saved;
      }
    } on Object catch (e) {
      try {
        await session?.abort();
      } on Object {
        // 原生会话可能已释放
      }
      error = _cleanError(e);
    } finally {
      _running = false;
      onChanged?.call();
    }
  }

  Future<void> _downloadText(DownloadSession session) async {
    int offset = 1;
    while (!_cancelled) {
      final DshWorkspaceText page = await client.readWorkspaceText(sessionId, path, offset: offset, limit: 500);
      if (_cancelled) return;
      if (page.bytes != null) total = page.bytes;
      if (page.lines > 0) {
        final String text = '${page.text}${page.eof ? '' : '\n'}';
        final Uint8List chunk = Uint8List.fromList(utf8.encode(text));
        await session.append(chunk);
        downloaded += chunk.length;
        onChanged?.call();
      }
      if (page.eof || page.lines == 0) break;
      offset = page.offset + page.lines;
    }
  }

  Future<void> _downloadBinary(DownloadSession session) async {
    int offset = 0;
    while (!_cancelled) {
      final DshWorkspaceBytes window = await client.readWorkspaceWindow(
        sessionId,
        path,
        offset: offset,
        length: 512 * 1024,
      );
      if (_cancelled) return;
      if (window.bytes != null) total = window.bytes;
      final Uint8List data = window.data;
      if (data.isEmpty) break;
      await session.append(data);
      downloaded += data.length;
      onChanged?.call();
      offset += data.length;
      if (window.eof) break;
    }
  }

  static String _cleanError(Object e) {
    final String s = '$e';
    return s.length > 200 ? '${s.substring(0, 200)}…' : s;
  }
}

/// 字节数格式化。
String formatBytes(int? bytes) {
  if (bytes == null) return '未知';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1048576) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  if (bytes < 1073741824) return '${(bytes / 1048576).toStringAsFixed(1)} MB';
  return '${(bytes / 1073741824).toStringAsFixed(2)} GB';
}
