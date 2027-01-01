import 'dart:convert';
import 'dart:io';

import 'package:dsh_remote/dsh_remote.dart';

/// 会话消息本地缓存：按 sessionId 存原始 SessionLogEvent（JSON），
/// 再进会话时秒开，snapshot 来了按 seq 合并去重。
class SessionCache {
  SessionCache._();

  static const int maxEvents = 300;
  static const int maxSessions = 20;

  static Directory get _dir {
    final Directory dir = Directory('${Directory.systemTemp.path}/dsh-session-cache');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  static File _file(String sessionId) {
    final String safe = sessionId.replaceAll(RegExp(r'[^A-Za-z0-9_.-]'), '_');
    return File('${_dir.path}/$safe.json');
  }

  static List<SessionLogEvent> load(String sessionId) {
    try {
      final File file = _file(sessionId);
      if (!file.existsSync()) return const <SessionLogEvent>[];
      final Object? raw = jsonDecode(file.readAsStringSync());
      if (raw is! Map) return const <SessionLogEvent>[];
      final Object? list = raw['events'];
      if (list is! List) return const <SessionLogEvent>[];
      return <SessionLogEvent>[
        for (final Object? item in list)
          if (item is Map) SessionLogEvent.fromJson(item),
      ];
    } on Object {
      return const <SessionLogEvent>[];
    }
  }

  static void save(String sessionId, Iterable<SessionLogEvent> events) {
    try {
      final List<Map<String, Object?>> list = <Map<String, Object?>>[
        for (final SessionLogEvent e in events)
          <String, Object?>{
            'seq': e.seq,
            'time': e.time.millisecondsSinceEpoch,
            'type': e.type,
            'data': e.data,
          },
      ];
      _file(sessionId).writeAsStringSync(jsonEncode(<String, Object?>{'v': 1, 'events': list}));
      _prune();
    } on Object {
      // 缓存失败不影响会话本身
    }
  }

  static void _prune() {
    try {
      final List<File> files = _dir.listSync().whereType<File>().where((File f) => f.path.endsWith('.json')).toList();
      if (files.length <= maxSessions) return;
      files.sort((File a, File b) => a.lastModifiedSync().compareTo(b.lastModifiedSync()));
      for (final File f in files.take(files.length - maxSessions)) {
        f.deleteSync();
      }
    } on Object {
      // 忽略
    }
  }

  static int totalBytes() {
    try {
      int total = 0;
      for (final FileSystemEntity e in _dir.listSync()) {
        if (e is File) total += e.lengthSync();
      }
      return total;
    } on Object {
      return 0;
    }
  }

  static void clear() {
    try {
      for (final FileSystemEntity e in _dir.listSync()) {
        if (e is File) e.deleteSync();
      }
    } on Object {
      // 忽略
    }
  }
}
