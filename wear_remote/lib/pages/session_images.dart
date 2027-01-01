import 'dart:typed_data';

import 'package:dsh_remote/dsh_remote.dart';
import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../theme/dsh_theme.dart';

/// 会话内 AI 阅读的图片：默认折叠为一行，点开展示缩略图；点缩略图放大。
/// 是否显示由设置「显示会话图片」控制（调用方决定是否渲染本组件）。
class SessionImages extends StatefulWidget {
  const SessionImages({
    super.key,
    required this.state,
    required this.sessionId,
    required this.images,
    required this.round,
    required this.theme,
    required this.colors,
  });

  final AppState state;
  final String sessionId;
  final List<ImageAttachment> images;
  final bool round;
  final ThemeData theme;
  final DshColors colors;

  @override
  State<SessionImages> createState() => _SessionImagesState();
}

class _SessionImagesState extends State<SessionImages> {
  static final Map<String, Uint8List> _cache = <String, Uint8List>{};
  static const int _cacheLimit = 24;

  bool _expanded = false;
  final Map<String, Future<Uint8List?>> _futures = <String, Future<Uint8List?>>{};

  @override
  void initState() {
    super.initState();
    // 设置 → 外观「图片默认展开」：新出现的图片块按此默认值展开/折叠，手动点开收起仍照常。
    _expanded = widget.state.imagesExpandedByDefault;
  }

  Future<Uint8List?> _bytes(ImageAttachment attachment) {
    final String id = attachment.attachmentId;
    final Uint8List? cached = _cache[id];
    if (cached != null) return Future<Uint8List?>.value(cached);
    return _futures.putIfAbsent(id, () async {
      final DshClient? client = widget.state.client;
      if (client == null) return null;
      try {
        final ({ImageAttachment attachment, Uint8List bytes}) res = await client.attachment(widget.sessionId, attachment);
        if (_cache.length >= _cacheLimit) {
          _cache.remove(_cache.keys.first);
        }
        _cache[id] = res.bytes;
        return res.bytes;
      } on Object {
        return null;
      }
    });
  }

  void _showFull(Uint8List bytes) {
    showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) => Dialog(
        insetPadding: const EdgeInsets.all(10),
        backgroundColor: Colors.black,
        child: Stack(
          children: <Widget>[
            InteractiveViewer(child: Center(child: Image.memory(bytes, fit: BoxFit.contain))),
            Positioned(
              right: 2,
              top: 2,
              child: IconButton(
                icon: const Icon(Icons.close, color: Colors.white, size: 18),
                onPressed: () => Navigator.of(dialogContext).pop(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.images.isEmpty) return const SizedBox.shrink();
    final bool round = widget.round;
    final ThemeData theme = widget.theme;
    final DshColors colors = widget.colors;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 3),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(round ? 10 : 8),
        border: Border.all(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6), width: 0.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            borderRadius: BorderRadius.circular(round ? 10 : 8),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: round ? 7 : 8, vertical: round ? 4 : 5),
              child: Row(
                children: <Widget>[
                  Icon(Icons.image_outlined, size: round ? 10 : 11, color: colors.textTertiary),
                  const SizedBox(width: 3),
                  Text(
                    '图片 ${widget.images.length} 张',
                    style: TextStyle(fontSize: round ? 8.5 : 9, color: colors.textTertiary, decoration: TextDecoration.none),
                  ),
                  const Spacer(),
                  Text(
                    _expanded ? '收起' : '点开',
                    style: TextStyle(fontSize: round ? 8 : 8.5, color: colors.textDisabled, decoration: TextDecoration.none),
                  ),
                  Icon(_expanded ? Icons.expand_less : Icons.expand_more, size: round ? 12 : 13, color: colors.textTertiary),
                ],
              ),
            ),
          ),
          if (_expanded)
            Padding(
              padding: EdgeInsets.fromLTRB(round ? 7 : 8, 0, round ? 7 : 8, round ? 5 : 6),
              child: Column(
                children: <Widget>[
                  for (final ImageAttachment a in widget.images)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: FutureBuilder<Uint8List?>(
                        future: _bytes(a),
                        builder: (BuildContext context, AsyncSnapshot<Uint8List?> snap) {
                          if (snap.connectionState != ConnectionState.done) {
                            return const SizedBox(
                              height: 48,
                              child: Center(child: SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))),
                            );
                          }
                          final Uint8List? bytes = snap.data;
                          if (bytes == null) {
                            return Text('图片加载失败', style: TextStyle(fontSize: 9, color: colors.textTertiary));
                          }
                          return GestureDetector(
                            onTap: () => _showFull(bytes),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.memory(bytes, height: round ? 110 : 130, fit: BoxFit.contain),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
