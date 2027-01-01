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
  const PromptPage({super.key, this.hint = '对 DSH 说点什么…', this.initial, this.running = false, this.initialMode});

  final String hint;
  final String? initial;
  final bool running;

  /// 68：从会话页底部「插话」进来时预选投递方式（'steer' / 'queue' / null=立即）。
  final String? initialMode;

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
  late _SendMode _mode;
  String? _error;

  @override
  void initState() {
    super.initState();
    _mode = switch (widget.initialMode) {
      'steer' => _SendMode.steer,
      'queue' => _SendMode.queue,
      _ => _SendMode.immediate,
    };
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
                // 68：顶部小标题 + 关闭
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        '发消息',
                        style: TextStyle(
                          fontSize: round ? 12 : 13,
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
                      iconSize: round ? 15 : 17,
                      icon: const Icon(Icons.close),
                      tooltip: '取消',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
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
                  // 83：附件 chip 只占一行、横向滚动——再多附件也不能把输入框挤没、把页面撑到划不动。
                  SizedBox(
                    height: 24,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: EdgeInsets.zero,
                      children: <Widget>[
                        for (int i = 0; i < _images.length; i++)
                          Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: _Chip(
                              label: _images[i].name ?? '图片 ${i + 1}',
                              onRemove: () => setState(() => _images.removeAt(i)),
                            ),
                          ),
                        for (int i = 0; i < _files.length; i++)
                          Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: _Chip(
                              label: _files[i].name,
                              onRemove: () => setState(() => _files.removeAt(i)),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 4),
                // 68：投递方式改成整行分段控件（立即发送 / 插话 / 本轮后）
                _ModeSegmented(mode: _mode, round: round, onChanged: (_SendMode m) => setState(() => _mode = m)),
                const SizedBox(height: 4),
                Row(
                  children: <Widget>[
                    _RoundAction(icon: Icons.image_outlined, onTap: _pickImages, label: '加图片'),
                    const SizedBox(width: 4),
                    _RoundAction(icon: Icons.attach_file, onTap: _pickFiles, label: '加文件'),
                    const Spacer(),
                    _RoundAction(icon: Icons.arrow_upward, onTap: _send, label: '发送', primary: true),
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
                SizedBox(height: round ? 8 : 2),
              ],
            ),
        ),
      ),
    );
  }
}

/// 68：投递方式分段控件（整行，选中段强调色底）。
class _ModeSegmented extends StatelessWidget {
  const _ModeSegmented({required this.mode, required this.round, required this.onChanged});

  final _SendMode mode;
  final bool round;
  final ValueChanged<_SendMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DshColors colors = DshColors.of(context);
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: theme.colorScheme.outlineVariant, width: 0.6),
      ),
      child: Row(
        children: <Widget>[
          for (final _SendMode m in _SendMode.values)
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: () => onChanged(m),
                child: Container(
                  padding: EdgeInsets.symmetric(vertical: round ? 4 : 5),
                  decoration: BoxDecoration(
                    color: m == mode ? theme.colorScheme.primaryContainer : Colors.transparent,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    m.label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: round ? 9 : 10,
                      fontWeight: m == mode ? FontWeight.w600 : FontWeight.w400,
                      color: m == mode ? theme.colorScheme.onPrimaryContainer : colors.textTertiary,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 68：底部圆形图标按钮（加图片 / 加文件 / 发送）。
class _RoundAction extends StatelessWidget {
  const _RoundAction({required this.icon, required this.onTap, required this.label, this.primary = false});

  final IconData icon;
  final VoidCallback onTap;
  final String label;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Tooltip(
      message: label,
      child: Material(
        color: primary ? theme.colorScheme.primary : theme.colorScheme.surfaceContainerHigh,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 30,
            height: 30,
            child: Icon(
              icon,
              size: 15,
              color: primary ? theme.colorScheme.onPrimary : theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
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
