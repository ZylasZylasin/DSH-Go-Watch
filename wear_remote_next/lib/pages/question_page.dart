import 'package:dsh_remote/dsh_remote.dart';
import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../theme/dsh_theme.dart';
import '../wear/shape.dart';
import '../wear/shell.dart';
import 'prompt_page.dart';

/// AI 提问的完整作答页：所有题目、全部选项、题干与说明都完整显示，不截断。
/// 支持单选 / 多选 / 自定义回答，一次提交全部题目。
class QuestionPage extends StatefulWidget {
  const QuestionPage({super.key, required this.state, required this.request});

  final AppState state;
  final UserQuestionRequest request;

  @override
  State<QuestionPage> createState() => _QuestionPageState();
}

class _QuestionPageState extends State<QuestionPage> {
  final Map<String, Set<String>> _selected = <String, Set<String>>{};
  final Map<String, String> _custom = <String, String>{};
  bool _busy = false;
  String? _error;

  Future<void> _editCustom(UserQuestion q) async {
    final PromptDraft? draft = await Navigator.of(context).push<PromptDraft>(
      MaterialPageRoute<PromptDraft>(
        builder: (_) => PromptPage(hint: '输入你的回答…', initial: _custom[q.id]),
      ),
    );
    if (draft == null || !mounted) return;
    final String text = draft.text.trim();
    setState(() {
      if (text.isEmpty) {
        _custom.remove(q.id);
      } else {
        _custom[q.id] = text;
        _selected.remove(q.id);
      }
      _error = null;
    });
  }

  Future<void> _submit() async {
    if (_busy) return;
    final List<QuestionAnswer> answers = <QuestionAnswer>[];
    int missing = 0;
    for (final UserQuestion q in widget.request.questions) {
      final String? custom = _custom[q.id]?.trim();
      if (custom != null && custom.isNotEmpty) {
        answers.add(QuestionAnswer(q.id, custom: custom));
        continue;
      }
      final Set<String> picked = _selected[q.id] ?? <String>{};
      if (picked.isEmpty) {
        missing++;
      } else {
        answers.add(QuestionAnswer(q.id, selected: picked.toList()));
      }
    }
    if (missing > 0) {
      setState(() => _error = '还有 $missing 题未作答');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    await widget.state.answerQuestion(widget.request, answers);
    if (!mounted) return;
    final bool still = widget.state
        .questionsFor(widget.request.sessionId)
        .any((UserQuestionRequest r) => r.eventId == widget.request.eventId);
    if (still) {
      setState(() {
        _busy = false;
        _error = widget.state.freshError ?? '提交失败';
      });
    } else {
      Navigator.of(context).pop(true);
    }
  }

  Future<void> _reject() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    await widget.state.rejectQuestion(widget.request);
    if (!mounted) return;
    final bool still = widget.state
        .questionsFor(widget.request.sessionId)
        .any((UserQuestionRequest r) => r.eventId == widget.request.eventId);
    if (still) {
      setState(() {
        _busy = false;
        _error = widget.state.freshError ?? '拒绝失败';
      });
    } else {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool round = WearShape.roundOf(context);
    final ThemeData theme = Theme.of(context);
    final DshColors colors = DshColors.of(context);
    final List<UserQuestion> qs = widget.request.questions;

    return WearPage(
      title: 'AI 提问',
      subtitle: qs.length > 1 ? '共 ${qs.length} 题' : '请作答',
      leading: IconButton(
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
        iconSize: round ? 15 : 17,
        icon: const Icon(Icons.arrow_back_ios_new),
        onPressed: () => Navigator.of(context).pop(false),
      ),
      child: Column(
        children: <Widget>[
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: <Widget>[
                for (int i = 0; i < qs.length; i++) ...<Widget>[
                  _questionBlock(context, qs[i], i, qs.length, round, theme, colors),
                  const SizedBox(height: 6),
                ],
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: round ? 9 : 10, color: theme.colorScheme.error),
                    ),
                  ),
                const SizedBox(height: 2),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: <Widget>[
              Expanded(
                child: FilledButton(
                  onPressed: _busy ? null : _submit,
                  style: FilledButton.styleFrom(
                    minimumSize: Size.zero,
                    padding: EdgeInsets.symmetric(vertical: round ? 6 : 8),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    textStyle: TextStyle(fontSize: round ? 10 : 11, fontWeight: FontWeight.w600),
                  ),
                  child: Text(_busy ? '处理中…' : '提交回答'),
                ),
              ),
              const SizedBox(width: 6),
              TextButton(
                onPressed: _busy ? null : _reject,
                style: TextButton.styleFrom(
                  minimumSize: Size.zero,
                  padding: EdgeInsets.symmetric(horizontal: 8, vertical: round ? 6 : 8),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  foregroundColor: theme.colorScheme.error,
                  textStyle: TextStyle(fontSize: round ? 10 : 11),
                ),
                child: const Text('拒绝'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _questionBlock(
    BuildContext context,
    UserQuestion q,
    int index,
    int total,
    bool round,
    ThemeData theme,
    DshColors colors,
  ) {
    final bool multi = q.multiSelect;
    final Set<String> picked = _selected[q.id] ?? <String>{};
    final String? custom = _custom[q.id];
    final String? header = q.header?.trim();
    final String? detail = q.detail?.trim();
    return Container(
      padding: EdgeInsets.symmetric(horizontal: round ? 8 : 10, vertical: round ? 6 : 7),
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(round ? 14 : 10),
        border: Border.all(color: theme.colorScheme.primary.withValues(alpha: 0.5), width: 0.7),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (total > 1 || (header != null && header.isNotEmpty))
            Text(
              <String>[
                if (total > 1) '第 ${index + 1}/${total} 题',
                if (header != null && header.isNotEmpty) header,
                if (multi) '多选',
              ].join(' · '),
              style: TextStyle(fontSize: round ? 8.5 : 9, color: colors.textTertiary, decoration: TextDecoration.none),
            ),
          const SizedBox(height: 2),
          // 题干完整显示，不限制行数、不省略。
          Text(
            q.question,
            style: TextStyle(
              fontSize: round ? 10 : 11,
              height: 1.35,
              color: theme.colorScheme.onSurface,
              decoration: TextDecoration.none,
            ),
          ),
          if (detail != null && detail.isNotEmpty) ...<Widget>[
            const SizedBox(height: 3),
            Text(
              detail,
              style: TextStyle(
                fontSize: round ? 9 : 9.5,
                height: 1.35,
                color: colors.textTertiary,
                decoration: TextDecoration.none,
              ),
            ),
          ],
          if (q.options.isNotEmpty) ...<Widget>[
            const SizedBox(height: 5),
            // 渲染全部选项（不截断数量），每个选项显示标签与说明。
            for (final QuestionOption option in q.options) ...<Widget>[
              _optionRow(theme, colors, round, option, picked.contains(option.label), multi, q),
              const SizedBox(height: 3),
            ],
          ],
          const SizedBox(height: 3),
          if (custom != null && custom.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '自定义：$custom',
                style: TextStyle(fontSize: round ? 9 : 10, color: theme.colorScheme.primary, height: 1.3),
              ),
            ),
          Wrap(
            spacing: 4,
            runSpacing: 3,
            children: <Widget>[
              _SmallButton(
                label: custom != null && custom.isNotEmpty ? '改自定义' : '自定义',
                color: theme.colorScheme.primary,
                onTap: () => _editCustom(q),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _optionRow(
    ThemeData theme,
    DshColors colors,
    bool round,
    QuestionOption option,
    bool selected,
    bool multi,
    UserQuestion q,
  ) {
    final String? desc = option.description?.trim();
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () {
        setState(() {
          _error = null;
          if (multi) {
            final Set<String> set = _selected.putIfAbsent(q.id, () => <String>{});
            if (!set.remove(option.label)) set.add(option.label);
            if (set.isNotEmpty) _custom.remove(q.id);
          } else {
            _selected[q.id] = <String>{option.label};
            _custom.remove(q.id);
          }
        });
      },
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: round ? 6 : 7, vertical: round ? 4 : 5),
        decoration: BoxDecoration(
          color: selected ? theme.colorScheme.primary.withValues(alpha: 0.22) : theme.colorScheme.surface.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? theme.colorScheme.primary : theme.colorScheme.outlineVariant,
            width: selected ? 0.9 : 0.5,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(
              selected ? Icons.check_circle_outline : (multi ? Icons.check_box_outline_blank : Icons.circle_outlined),
              size: round ? 11 : 12,
              color: selected ? theme.colorScheme.primary : colors.textTertiary,
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    option.label,
                    style: TextStyle(
                      fontSize: round ? 9.5 : 10.5,
                      height: 1.3,
                      color: theme.colorScheme.onSurface,
                      decoration: TextDecoration.none,
                    ),
                  ),
                  if (desc != null && desc.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: Text(
                        desc,
                        style: TextStyle(
                          fontSize: round ? 8.5 : 9,
                          height: 1.3,
                          color: colors.textTertiary,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SmallButton extends StatelessWidget {
  const _SmallButton({required this.label, required this.color, required this.onTap});

  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: 0.6), width: 0.7),
        ),
        child: Text(
          label,
          style: TextStyle(fontSize: 9, fontWeight: FontWeight.w600, color: color, decoration: TextDecoration.none),
        ),
      ),
    );
  }
}
