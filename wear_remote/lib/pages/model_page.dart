import 'package:dsh_remote/dsh_remote.dart';
import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../theme/dsh_theme.dart';
import '../wear/shape.dart';
import '../wear/shell.dart';

/// 模型与思考强度：列出主机返回的模型目录，点模型后再选它的思考强度档。
class ModelPage extends StatefulWidget {
  const ModelPage({super.key, required this.state, required this.sessionId, this.current});

  final AppState state;
  final String sessionId;
  final ModelSelection? current;

  @override
  State<ModelPage> createState() => _ModelPageState();
}

class _ModelPageState extends State<ModelPage> {
  bool _busy = false;
  String? _error;

  /// 79：优先用刚切好的最新选择（AppState 本地覆盖），没有再退回打开页面时的快照。
  ModelSelection? get _current => widget.state.modelOverrideFor(widget.sessionId) ?? widget.current;

  @override
  void initState() {
    super.initState();
    widget.state.loadModels();
  }

  Future<void> _apply(String provider, String model, String? effort) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final bool ok = await widget.state.setSessionModel(widget.sessionId, provider, model, reasoningEffort: effort);
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      Navigator.of(context).pop(true);
    } else {
      setState(() => _error = widget.state.freshError ?? '切换失败');
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool round = WearShape.roundOf(context);
    final ThemeData theme = Theme.of(context);
    final DshColors colors = DshColors.of(context);
    final ModelCatalog? catalog = widget.state.modelCatalog;
    final List<ModelInfo> models = catalog?.models.toList() ?? <ModelInfo>[];
    final ModelSelection? current = _current;

    return WearPage(
      title: '模型',
      subtitle: current == null ? '选择模型与思考强度' : '当前 ${current.model}${current.reasoningEffort == null ? '' : ' · ${current.reasoningEffort}'}',
      leading: IconButton(
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
        iconSize: round ? 15 : 17,
        icon: const Icon(Icons.arrow_back_ios_new),
        onPressed: () => Navigator.of(context).pop(false),
      ),
      child: _busy
          ? const Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)))
          : models.isEmpty
              ? Center(
                  child: Text(
                    _error ?? (catalog == null ? '正在读取模型目录…' : '主机没有返回可用模型（可能没配密钥）'),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: round ? 9.5 : 10.5, color: _error == null ? colors.textTertiary : theme.colorScheme.error),
                  ),
                )
              : ListView(
                  padding: EdgeInsets.zero,
                  children: <Widget>[
                    // 按上游（provider 分组）分栏：catalog.groups 来自宿主模型目录。
                    for (final ProviderGroup group in catalog!.groups) ...<Widget>[
                      if (group.models.isNotEmpty) ...<Widget>[
                        _groupHeader(context, group.name),
                        for (final ModelInfo m in group.models) ...<Widget>[
                          _modelTile(context, m, round, colors, current),
                          const SizedBox(height: 5),
                        ],
                        const SizedBox(height: 3),
                      ],
                    ],
                    const SizedBox(height: 6),
                  ],
                ),
    );
  }

  /// 上游分组标题。
  Widget _groupHeader(BuildContext context, String title) {
    final DshColors colors = DshColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 4, top: 2),
      child: Text(
        title,
        style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w600, letterSpacing: 0.6, color: colors.textTertiary),
      ),
    );
  }

  Widget _modelTile(BuildContext context, ModelInfo m, bool round, DshColors colors, ModelSelection? current) {
    final bool selected = current?.provider == m.provider && current?.model == m.id;
    return WearTile(
      icon: selected ? Icons.check_circle_outline : Icons.circle_outlined,
      title: m.name,
      subtitle: m.efforts.isNotEmpty ? '${m.efforts.length} 档思考' : null,
      accent: selected,
      trailingText: selected ? '当前' : null,
      onTap: () async {
        if (m.efforts.isEmpty) {
          await _apply(m.provider, m.id, null);
          return;
        }
        if (!context.mounted) return;
        final ({String? effort})? picked = await Navigator.of(context).push<({String? effort})>(
          MaterialPageRoute<({String? effort})>(
            builder: (_) => _EffortPage(model: m, current: _current),
          ),
        );
        if (picked == null || !mounted) return;
        await _apply(m.provider, m.id, picked.effort);
      },
    );
  }
}

/// 一个模型的思考强度档（第一个是「默认」）。
class _EffortPage extends StatelessWidget {
  const _EffortPage({required this.model, this.current});

  final ModelInfo model;
  final ModelSelection? current;

  @override
  Widget build(BuildContext context) {
    final bool round = WearShape.roundOf(context);
    final DshColors colors = DshColors.of(context);
    final bool sameModel = current?.provider == model.provider && current?.model == model.id;

    return WearPage(
      title: model.name,
      subtitle: '思考强度',
      leading: IconButton(
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
        iconSize: round ? 15 : 17,
        icon: const Icon(Icons.arrow_back_ios_new),
        onPressed: () => Navigator.of(context).pop(),
      ),
      child: ListView(
        padding: EdgeInsets.zero,
        children: <Widget>[
          WearTile(
            icon: Icons.circle_outlined,
            title: '默认',
            subtitle: model.defaultEffort == null ? '让模型自己选' : '主机默认 ${model.defaultEffort}',
            accent: sameModel && current?.reasoningEffort == null,
            onTap: () => Navigator.of(context).pop((effort: null)),
          ),
          const SizedBox(height: 4),
          for (final ReasoningEffort e in model.efforts) ...<Widget>[
            WearTile(
              icon: Icons.circle_outlined,
              title: e.name,
              subtitle: e.description ?? e.id,
              accent: sameModel && current?.reasoningEffort == e.id,
              onTap: () => Navigator.of(context).pop((effort: e.id)),
            ),
            const SizedBox(height: 4),
          ],
          if (model.efforts.isEmpty)
            Padding(
              padding: const EdgeInsets.all(6),
              child: Text(
                '这个模型没有可选思考强度。',
                style: TextStyle(fontSize: round ? 9 : 10, color: colors.textTertiary),
              ),
            ),
        ],
      ),
    );
  }
}
