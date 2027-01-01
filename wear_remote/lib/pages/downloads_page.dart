import 'dart:async';

import 'package:flutter/material.dart';

import '../net/downloads.dart';
import '../state/app_state.dart';
import '../theme/dsh_theme.dart';
import '../wear/file_kind.dart';
import '../wear/round_menu.dart';
import '../wear/shape.dart';
import '../wear/shell.dart';
import 'workspace_download.dart';

/// 下载管理：进行中任务（进度 / 停止）+ 已下载文件（删除 / 刷新）。
class DownloadsPage extends StatefulWidget {
  const DownloadsPage({super.key, required this.state});

  final AppState state;

  @override
  State<DownloadsPage> createState() => _DownloadsPageState();
}

class _DownloadsPageState extends State<DownloadsPage> {
  List<DownloadedFile> _files = const <DownloadedFile>[];
  bool _loading = true;
  String? _message;
  /// 上一帧仍在运行的任务；用来检测「刚刚完成」，完成即自动重查已下载文件列表。
  Set<WorkspaceDownloadTask> _running = <WorkspaceDownloadTask>{};

  @override
  void initState() {
    super.initState();
    widget.state.downloadManager.addListener(_onChanged);
    _running = <WorkspaceDownloadTask>{
      for (final WorkspaceDownloadTask t in widget.state.downloadManager.tasks)
        if (t.running) t,
    };
    _load();
  }

  @override
  void dispose() {
    widget.state.downloadManager.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (!mounted) return;
    final Set<WorkspaceDownloadTask> nowRunning = <WorkspaceDownloadTask>{
      for (final WorkspaceDownloadTask t in widget.state.downloadManager.tasks)
        if (t.running) t,
    };
    final bool anyFinished = _running.any((WorkspaceDownloadTask t) => !nowRunning.contains(t));
    _running = nowRunning;
    setState(() {});
    if (anyFinished) {
      // 有任务刚结束（完成/失败/取消）：重新查一次已下载文件，新落盘的文件立即出现在列表中（V26 修 76）。
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    final List<DownloadedFile> list = await Downloads.list();
    if (!mounted) return;
    setState(() {
      _files = list;
      _loading = false;
    });
  }

  Future<void> _delete(DownloadedFile f) async {
    final bool ok = await showRoundConfirm(
      context,
      title: '删除文件？',
      message: f.name,
      confirmLabel: '删除',
      danger: true,
    );
    if (!ok) return;
    final bool done = await Downloads.delete(f);
    if (!mounted) return;
    setState(() => _message = done ? '已删除 ${f.name}' : '删除失败');
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final bool round = WearShape.roundOf(context);
    final ThemeData theme = Theme.of(context);
    final DshColors colors = DshColors.of(context);
    // 进行中的任务在上方显示进度；失败的任务把原因留在列表里（不再无声消失）；
    // 成功的文件由下方实际文件列表呈现（任务结束时 _onChanged 会自动重查）。
    final List<WorkspaceDownloadTask> tasks = widget.state.downloadManager.active;
    final List<WorkspaceDownloadTask> failed = widget.state.downloadManager.tasks
        .where((WorkspaceDownloadTask t) => !t.running && t.error != null)
        .toList(growable: false);

    return WearPage(
      title: '下载管理',
      subtitle: '${_files.length} 个文件${tasks.isNotEmpty ? ' · ${tasks.length} 进行中' : ''}',
      leading: IconButton(
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
        iconSize: round ? 15 : 17,
        icon: const Icon(Icons.arrow_back_ios_new),
        onPressed: () => Navigator.of(context).pop(),
      ),
      trailing: <Widget>[
        IconButton(
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
          iconSize: round ? 15 : 17,
          icon: const Icon(Icons.refresh),
          onPressed: _load,
        ),
      ],
      child: _loading
          ? const Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)))
          : ListView(
              padding: EdgeInsets.zero,
              children: <Widget>[
                for (final WorkspaceDownloadTask t in tasks) ...<Widget>[
                  _TaskTile(task: t, round: round, theme: theme, colors: colors),
                  const SizedBox(height: 4),
                ],
                for (final WorkspaceDownloadTask t in failed) ...<Widget>[
                  _TaskTile(task: t, round: round, theme: theme, colors: colors),
                  const SizedBox(height: 4),
                ],
                if (_message != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(_message!, style: TextStyle(fontSize: 8.5, color: colors.textTertiary)),
                  ),
                if (_files.isEmpty && tasks.isEmpty && failed.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(
                      '还没有下载过文件。',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: round ? 10 : 11, color: colors.textTertiary),
                    ),
                  ),
                for (final DownloadedFile f in _files) ...<Widget>[
                  WearTile(
                    icon: detectWorkspaceFile(f.name).icon,
                    title: f.name,
                    subtitle: '${formatBytes(f.size)} · ${_date(f.date)}',
                    trailingText: '操作',
                    onTap: () => _showActions(f),
                    onLongPress: () => _showActions(f),
                  ),
                  const SizedBox(height: 4),
                ],
                const SizedBox(height: 8),
              ],
            ),
    );
  }

  static String _date(DateTime d) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${d.month}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
  }

  /// 已下载文件的操作：用其他应用打开 / 分享 / 删除。
  Future<void> _showActions(DownloadedFile f) async {
    final String? action = await showRoundMenu(
      context,
      title: f.name,
      items: <RoundMenuItem>[
        RoundMenuItem('用其他应用打开', 'open', icon: Icons.open_in_new),
        RoundMenuItem('分享', 'share', icon: Icons.share_outlined),
        RoundMenuItem('删除', 'delete', icon: Icons.delete_outline, color: Theme.of(context).colorScheme.error),
      ],
    );
    if (!mounted || action == null) return;
    if (action == 'open') {
      final bool ok = await Downloads.open(f);
      if (mounted && !ok) setState(() => _message = '没有可用的应用');
    } else if (action == 'share') {
      final bool ok = await Downloads.share(f);
      if (mounted && !ok) setState(() => _message = '没有可用的分享应用');
    } else if (action == 'delete') {
      await _delete(f);
    }
  }
}

/// 进行中 / 已完成的下载任务行。
class _TaskTile extends StatelessWidget {
  const _TaskTile({required this.task, required this.round, required this.theme, required this.colors});

  final WorkspaceDownloadTask task;
  final bool round;
  final ThemeData theme;
  final DshColors colors;

  @override
  Widget build(BuildContext context) {
    final int? total = task.totalBytes;
    final String pct = (total != null && total > 0) ? '${((task.downloaded * 100) ~/ total).clamp(0, 100)}% · ' : '';
    final String subtitle = task.running
        ? '下载中 $pct${formatBytes(task.downloaded)}${total != null ? ' / ${formatBytes(total)}' : ''}'
        : (task.error != null
            ? '失败：${task.error}'
            : (task.savedPath != null ? '已保存：${task.savedPath}' : (task.cancelled ? '已停止' : '')));
    return Container(
      padding: EdgeInsets.symmetric(horizontal: round ? 8 : 9, vertical: round ? 4 : 5),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(round ? 12 : 10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  task.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: round ? 9.5 : 10.5,
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurface,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
              if (task.running)
                InkWell(
                  onTap: () => task.cancel(),
                  borderRadius: BorderRadius.circular(10),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                    child: Text(
                      '停止',
                      style: TextStyle(
                        fontSize: round ? 8.5 : 9.5,
                        color: theme.colorScheme.error,
                        fontWeight: FontWeight.w600,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          if (task.running) ...<Widget>[
            const SizedBox(height: 2),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(value: task.progress, minHeight: 4),
            ),
          ],
          if (subtitle.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: round ? 8 : 8.5, color: colors.textTertiary, decoration: TextDecoration.none),
              ),
            ),
        ],
      ),
    );
  }
}
