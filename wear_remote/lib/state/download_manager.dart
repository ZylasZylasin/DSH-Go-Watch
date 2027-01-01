import 'package:dsh_remote/dsh_remote.dart';
import 'package:flutter/foundation.dart';

import '../pages/workspace_download.dart';

/// 全局下载管理器：下载任务不随页面销毁而取消，退出下载页后继续，
/// 下载管理页可查看进行中任务与已完成文件。
class DownloadManager extends ChangeNotifier {
  final Map<String, WorkspaceDownloadTask> _tasks = <String, WorkspaceDownloadTask>{};

  static String keyFor(String sessionId, String path) => '$sessionId::$path';

  /// 当前任务（可能已完成或失败，仍在表里供查看结果）。
  WorkspaceDownloadTask? taskFor(String sessionId, String path) => _tasks[keyFor(sessionId, path)];

  /// 所有任务（含进行中 / 已完成 / 失败）。
  List<WorkspaceDownloadTask> get tasks => _tasks.values.toList(growable: false);

  List<WorkspaceDownloadTask> get active =>
      _tasks.values.where((WorkspaceDownloadTask t) => t.running).toList(growable: false);

  /// 开始（或复用已有）下载任务。页面 dispose 不会取消它。
  WorkspaceDownloadTask start({
    required DshClient client,
    required String sessionId,
    required String path,
    required String name,
    required WorkspaceDownloadKind kind,
    int? hintTotalBytes,
  }) {
    final String key = keyFor(sessionId, path);
    final WorkspaceDownloadTask? existing = _tasks[key];
    if (existing != null && existing.running) return existing;
    final WorkspaceDownloadTask task = WorkspaceDownloadTask(
      client: client,
      sessionId: sessionId,
      path: path,
      name: name,
      kind: kind,
      hintTotalBytes: hintTotalBytes,
      onChanged: notifyListeners,
    );
    _tasks[key] = task;
    notifyListeners();
    task.start().whenComplete(() {
      // V26 修 76：完成后不再 8 秒自动移除任务记录（否则文件页的「已保存」与失败原因会无声消失）。
      // 记录保留到同一路径重新下载（上面会替换）或调用 clearFinished() 为止。
      notifyListeners();
    });
    return task;
  }

  void cancel(String sessionId, String path) {
    _tasks[keyFor(sessionId, path)]?.cancel();
  }

  void cancelAll() {
    for (final WorkspaceDownloadTask t in _tasks.values) {
      if (t.running) t.cancel();
    }
  }

  /// 移除已完成/已取消/失败的记录（进行中的不动）。
  void clearFinished() {
    _tasks.removeWhere((String _, WorkspaceDownloadTask t) => !t.running);
    notifyListeners();
  }
}
