import 'dart:typed_data';

import 'package:dsh_remote/dsh_remote.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../theme/dsh_theme.dart';
import '../wear/shape.dart';
import '../wear/shell.dart';

/// 一次待发送的内容：文本 + 图片 + 文件 + 投递方式。
class PromptDraft {
  const PromptDraft({
    required this.text,
    required this.mode,
    this.images = const <PromptImage>[],
    this.files = const <PromptFile>[],
  });

  final String text;
  final PromptMode mode;
  final List<PromptImage> images;
  final List<PromptFile> files;
}

class PromptFile {
  const PromptFile(this.name, this.bytes);

  final String name;
  final Uint8List bytes;
}

/// 手表输入页：圆屏适配 + 三种投递方式 + 附件。
class PromptPage extends StatefulWidget {
  const PromptPage({super.key, this.hint = '对 DSH 说点什么…', this.initial, this.running = false});

  final String hint;
  final String? initial;
  final bool running;

  @override
  State<PromptPage> createState() => _PromptPageState();
}

enum _SendMode { immediate, steer, queue }

extension on _SendMode {
  String get label => switch (this) {
        _SendMode.immediate => '立即发送',
        _SendMode.steer => '插话',
        _SendMode.queue => '本轮后发',
      };

  PromptMode get wire => this == _SendMode.queue ? PromptMode.queue : PromptMode.steer;
}

class _PromptPageState extends State<PromptPage> {
  late final TextEditingController _controller = TextEditingController(text: widget.initial);
  final FocusNode _focus = FocusNode();
  final List<PromptImage> _images = <PromptImage>[];
  final List<PromptFile> _files = <PromptFile>[];
  _SendMode _mode = _SendMode.immediate;
  String? _error;

  @override
  void initState() {
    super.initState();
    // 不用 autofocus：路由转场期间它可能建立两次 IME 连接，
    // Wear 键盘的预览区会跟字段脱节（删字后预览残留「虚空文字」）。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) FocusScope.of(context).requestFocus(_focus);
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pickImages() async {
    try {
      // 用 image/* 通配，不再按 5 个扩展名过滤，避免漏掉 heic / bmp / tiff 等格式。
      const XTypeGroup group = XTypeGroup(label: '图片', mimeTypes: <String>['image/*']);
      final List<XFile> picked = await openFiles(acceptedTypeGroups: <XTypeGroup>[group]);
      if (picked.isEmpty) return;
      final List<PromptImage> added = <PromptImage>[];
      for (final XFile file in picked) {
        final Uint8List bytes = await file.readAsBytes();
        final String name = file.name.toLowerCase();
        final String media = name.endsWith('.png')
            ? 'image/png'
            : name.endsWith('.webp')
                ? 'image/webp'
                : name.endsWith('.gif')
                    ? 'image/gif'
                    : 'image/jpeg';
        added.add(PromptImage.fromBytes(bytes, mediaType: media, name: file.name));
      }
      if (!mounted) return;
      setState(() {
        _images.addAll(added);
        _error = null;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = '这台手表没有可用的图片选择器：$error');
    }
  }

  Future<void> _pickFiles() async {
    try {
      // 明确「所有文件」：intent 用 */*，不过滤扩展名/MIME。
      const XTypeGroup all = XTypeGroup(label: '所有文件');
      final List<XFile> picked = await openFiles(acceptedTypeGroups: <XTypeGroup>[all]);
      if (picked.isEmpty) return;
      final List<PromptFile> added = <PromptFile>[];
      for (final XFile file in picked) {
        final Uint8List bytes = await file.readAsBytes();
        if (bytes.length > 30 * 1024 * 1024) {
          setState(() => _error = '文件太大（超过 30 MB）：${file.name}');
          continue;
        }
        added.add(PromptFile(file.name, bytes));
      }
      if (!mounted) return;
      setState(() {
        _files.addAll(added);
        _error = null;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = '这台手表没有可用的文件选择器：$error');
    }
  }

  void _send() {
    final String text = _controller.text.trim();
    if (text.isEmpty && _images.isEmpty && _files.isEmpty) {
      setState(() => _error = '写点内容，或加一张图片/一个文件');
      return;
    }
    Navigator.of(context).pop(
      PromptDraft(text: text, mode: _mode.wire, images: List<PromptImage>.of(_images), files: List<PromptFile>.of(_files)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool round = WearShape.roundOf(context);
    final ThemeData theme = Theme.of(context);
    final DshSurfaces? surfaces = DshSurfaces.maybeOf(context);
    final DshColors colors = DshColors.of(context);

    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      // 圆屏安全区与其它页面保持一致（横 15.5% / 顶 13.5% / 底 7%）。
      body: SafeArea(
        child: WearShell(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Expanded(
                  child: Container(
                    padding: EdgeInsets.symmetric(horizontal: round ? 8 : 9, vertical: round ? 5 : 6),
                    decoration: BoxDecoration(
                      color: surfaces?.card.fallbackFill ?? theme.colorScheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(round ? 14 : 10),
                    ),
                    child: TextField(
                      controller: _controller,
                      focusNode: _focus,
                      maxLines: null,
                      expands: true,
                      textAlignVertical: TextAlignVertical.top,
                      style: TextStyle(
                        fontSize: round ? 11 : 12,
                        color: theme.colorScheme.onSurface,
                        decoration: TextDecoration.none,
                      ),
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: widget.hint,
                        hintStyle: TextStyle(
                          fontSize: round ? 10 : 11,
                          color: colors.textDisabled,
                          decoration: TextDecoration.none,
                        ),
                        border: InputBorder.none,
                      ),
                    ),
                  ),
                ),
                if (_images.isNotEmpty || _files.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 4,
                    runSpacing: 3,
                    children: <Widget>[
                      for (int i = 0; i < _images.length; i++)
                        _Chip(
                          label: _images[i].name ?? '图片 ${i + 1}',
                          onRemove: () => setState(() => _images.removeAt(i)),
                        ),
                      for (int i = 0; i < _files.length; i++)
                        _Chip(
                          label: _files[i].name,
                          onRemove: () => setState(() => _files.removeAt(i)),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 5),
                // 投递方式：立即（steer）/ 插话（steer）/ 本轮后（queue）
                Row(
                  children: <Widget>[
                    for (final _SendMode mode in _SendMode.values)
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: _ModeChip(
                          label: mode.label,
                          selected: _mode == mode,
                          onTap: () => setState(() => _mode = mode),
                          round: round,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 5),
                Row(
                  children: <Widget>[
                    _IconAction(icon: Icons.image_outlined, onTap: _pickImages, label: '加图片'),
                    const SizedBox(width: 2),
                    _IconAction(icon: Icons.attach_file, onTap: _pickFiles, label: '加文件'),
                    const SizedBox(width: 2),
                    _IconAction(
                      icon: Icons.close,
                      onTap: () => Navigator.of(context).pop(),
                      label: '取消',
                    ),
                    const Spacer(),
                    FilledButton(
                      onPressed: _send,
                      style: FilledButton.styleFrom(
                        minimumSize: Size.zero,
                        padding: EdgeInsets.symmetric(horizontal: round ? 12 : 14, vertical: round ? 6 : 7),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        textStyle: TextStyle(fontSize: round ? 10 : 11, fontWeight: FontWeight.w600),
                      ),
                      child: const Text('发送'),
                    ),
                  ],
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      _error!,
                      style: TextStyle(fontSize: 8.5, color: theme.colorScheme.error),
                    ),
                  ),
                // 圆屏底部还有一段弧，按钮行再抬一点，否则「发送」会被切掉。
                SizedBox(height: round ? 12 : 2),
              ],
            ),
        ),
      ),
    );
  }
}

class _ModeChip extends StatelessWidget {
  const _ModeChip({required this.label, required this.selected, required this.onTap, required this.round});

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool round;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: round ? 6 : 7, vertical: 3),
        decoration: BoxDecoration(
          color: selected ? theme.colorScheme.primary.withValues(alpha: 0.22) : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? theme.colorScheme.primary : theme.colorScheme.outlineVariant,
            width: 0.7,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: round ? 8.5 : 9.5,
            color: selected ? theme.colorScheme.primary : DshColors.of(context).textTertiary,
            decoration: TextDecoration.none,
          ),
        ),
      ),
    );
  }
}

class _IconAction extends StatelessWidget {
  const _IconAction({required this.icon, required this.onTap, required this.label});

  final IconData icon;
  final VoidCallback onTap;
  final String label;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
      iconSize: 15,
      icon: Icon(icon),
      tooltip: label,
      onPressed: onTap,
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.onRemove});

  final String label;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Container(
      constraints: const BoxConstraints(maxWidth: 110),
      padding: const EdgeInsets.only(left: 6, right: 2, top: 2, bottom: 2),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 8.5,
                color: theme.colorScheme.onSecondaryContainer,
                decoration: TextDecoration.none,
              ),
            ),
          ),
          InkResponse(
            onTap: onRemove,
            radius: 10,
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: Icon(Icons.close, size: 11, color: theme.colorScheme.onSecondaryContainer),
            ),
          ),
        ],
      ),
    );
  }
}

/// 设置页里只改一行文字用的极简输入页（返回 String）。
class TextEditPage extends StatefulWidget {
  const TextEditPage({super.key, required this.hint, required this.initial});

  final String hint;
  final String initial;

  @override
  State<TextEditPage> createState() => _TextEditPageState();
}

class _TextEditPageState extends State<TextEditPage> {
  late final TextEditingController _controller = TextEditingController(text: widget.initial);
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) FocusScope.of(context).requestFocus(_focus);
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool round = WearShape.roundOf(context);
    final ThemeData theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      body: SafeArea(
        child: WearShell(
          child: Column(
            children: <Widget>[
              Expanded(
                child: TextField(
                  controller: _controller,
                  focusNode: _focus,
                  maxLines: null,
                  expands: true,
                  textAlignVertical: TextAlignVertical.top,
                  style: TextStyle(
                    fontSize: round ? 11 : 12,
                    color: theme.colorScheme.onSurface,
                    decoration: TextDecoration.none,
                  ),
                  decoration: InputDecoration(
                    hintText: widget.hint,
                    hintStyle: TextStyle(fontSize: round ? 10 : 11, color: DshColors.of(context).textDisabled),
                    border: InputBorder.none,
                  ),
                ),
              ),
              Row(
                children: <Widget>[
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: TextButton.styleFrom(
                      minimumSize: Size.zero,
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('取消', style: TextStyle(fontSize: 10)),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(_controller.text),
                    style: FilledButton.styleFrom(
                      minimumSize: Size.zero,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      textStyle: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600),
                    ),
                    child: const Text('确定'),
                  ),
                ],
              ),
              SizedBox(height: round ? 10 : 2),
            ],
          ),
        ),
      ),
    );
  }
}
