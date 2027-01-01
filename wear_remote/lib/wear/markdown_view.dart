import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/dsh_theme.dart';

/// 轻量 Markdown 块模型（纯 Dart，无第三方依赖；手表端够用即可）。
sealed class MdBlock {
  const MdBlock();
}

final class MdHeading extends MdBlock {
  const MdHeading(this.level, this.text);
  final int level;
  final String text;
}

final class MdParagraph extends MdBlock {
  const MdParagraph(this.text);
  final String text;
}

final class MdCodeBlock extends MdBlock {
  const MdCodeBlock(this.code, this.lang);
  final String code;
  final String? lang;
}

final class MdQuoteBlock extends MdBlock {
  const MdQuoteBlock(this.text);
  final String text;
}

final class MdListItem {
  const MdListItem(this.text, this.level, this.marker);
  final String text;
  final int level;
  final String marker;
}

final class MdListBlock extends MdBlock {
  const MdListBlock(this.items);
  final List<MdListItem> items;
}

final class MdHorizontalRule extends MdBlock {
  const MdHorizontalRule();
}

final class MdTableBlock extends MdBlock {
  const MdTableBlock(this.header, this.rows);
  final List<String> header;
  final List<List<String>> rows;
}

final RegExp _fenceRe = RegExp(r'^\s*(```+|~~~+)\s*([^\s`]*)\s*$');
final RegExp _headingRe = RegExp(r'^\s{0,3}(#{1,6})\s+(.*?)\s*#*\s*$');
final RegExp _hrRe = RegExp(r'^\s{0,3}([-*_])(\s*\1){2,}\s*$');
final RegExp _quoteRe = RegExp(r'^\s{0,3}>\s?');
final RegExp _ulRe = RegExp(r'^(\s*)[-*+]\s+(.*)$');
final RegExp _olRe = RegExp(r'^(\s*)(\d+)[.)]\s+(.*)$');
final RegExp _tableSepRe = RegExp(r'^\s*\|?\s*:?-+:?\s*(\|\s*:?-+:?\s*)+\|?\s*$');

/// 把 Markdown 源码解析成块列表（标题 / 段落 / 代码块 / 引用 / 列表 / 分割线 / 表格）。
List<MdBlock> parseMarkdown(String source) {
  final List<String> lines = source.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n');
  final List<MdBlock> blocks = <MdBlock>[];
  int i = 0;
  while (i < lines.length) {
    final String line = lines[i];
    if (line.trim().isEmpty) {
      i++;
      continue;
    }
    // 围栏代码块
    final RegExpMatch? fence = _fenceRe.firstMatch(line);
    if (fence != null) {
      final String marker = fence.group(1)!;
      final String lang = fence.group(2) ?? '';
      final String close = marker.substring(0, 3);
      final List<String> buf = <String>[];
      i++;
      while (i < lines.length && !lines[i].trimLeft().startsWith(close)) {
        buf.add(lines[i]);
        i++;
      }
      if (i < lines.length) i++;
      blocks.add(MdCodeBlock(buf.join('\n'), lang.isEmpty ? null : lang));
      continue;
    }
    // 标题
    final RegExpMatch? heading = _headingRe.firstMatch(line);
    if (heading != null) {
      blocks.add(MdHeading(heading.group(1)!.length, heading.group(2)!));
      i++;
      continue;
    }
    // 分割线
    if (_hrRe.hasMatch(line)) {
      blocks.add(const MdHorizontalRule());
      i++;
      continue;
    }
    // 表格（表头行 + 分隔行）
    if (_isTableStart(lines, i)) {
      final List<String> header = splitTableRow(lines[i]);
      final int cols = header.length;
      i += 2;
      final List<List<String>> rows = <List<String>>[];
      while (i < lines.length && lines[i].trim().isNotEmpty && lines[i].contains('|')) {
        final List<String> cells = splitTableRow(lines[i]);
        rows.add(<String>[
          for (int c = 0; c < cols; c++) c < cells.length ? cells[c] : '',
        ]);
        i++;
      }
      blocks.add(MdTableBlock(header, rows));
      continue;
    }
    // 引用
    if (_quoteRe.hasMatch(line)) {
      final List<String> buf = <String>[];
      while (i < lines.length && _quoteRe.hasMatch(lines[i])) {
        buf.add(lines[i].replaceFirst(_quoteRe, ''));
        i++;
      }
      blocks.add(MdQuoteBlock(buf.join('\n')));
      continue;
    }
    // 列表
    if (_listMatch(line) != null) {
      final List<MdListItem> items = <MdListItem>[];
      while (i < lines.length) {
        final ({int level, String marker, String text})? m = _listMatch(lines[i]);
        if (m == null) break;
        items.add(MdListItem(m.text, m.level, m.marker));
        i++;
      }
      blocks.add(MdListBlock(items));
      continue;
    }
    // 段落：一直吃到空行或下一个块起点
    final List<String> buf = <String>[];
    while (i < lines.length && lines[i].trim().isNotEmpty && !_startsBlock(lines, i)) {
      buf.add(lines[i].trim());
      i++;
    }
    if (buf.isEmpty) {
      // 防御：认不出但也不该卡死
      buf.add(line.trim());
      i++;
    }
    blocks.add(MdParagraph(buf.join('\n')));
  }
  return blocks;
}

bool _startsBlock(List<String> lines, int i) {
  final String line = lines[i];
  if (_fenceRe.hasMatch(line)) return true;
  if (_headingRe.hasMatch(line)) return true;
  if (_hrRe.hasMatch(line)) return true;
  if (_quoteRe.hasMatch(line)) return true;
  if (_listMatch(line) != null) return true;
  if (_isTableStart(lines, i)) return true;
  return false;
}

bool _isTableStart(List<String> lines, int i) {
  if (i + 1 >= lines.length) return false;
  final String head = lines[i];
  final String sep = lines[i + 1];
  if (!head.contains('|')) return false;
  return _tableSepRe.hasMatch(sep);
}

({int level, String marker, String text})? _listMatch(String line) {
  final RegExpMatch? u = _ulRe.firstMatch(line);
  if (u != null) {
    final int indent = u.group(1)!.replaceAll('\t', '    ').length;
    return (level: indent ~/ 2, marker: '•', text: u.group(2)!);
  }
  final RegExpMatch? o = _olRe.firstMatch(line);
  if (o != null) {
    final int indent = o.group(1)!.replaceAll('\t', '    ').length;
    return (level: indent ~/ 2, marker: '${o.group(2)}.', text: o.group(3)!);
  }
  return null;
}

/// 拆分表格行：去掉首尾竖线后按 `|` 切，单元格去空白。
List<String> splitTableRow(String line) {
  String s = line.trim();
  if (s.startsWith('|')) s = s.substring(1);
  if (s.endsWith('|')) s = s.substring(0, s.length - 1);
  return s.split('|').map((String c) => c.trim()).toList();
}

/// 解析一行内的行内标记：**粗体**、*斜体*、~~删除线~~、`行内代码`、[文字](链接)。
List<InlineSpan> parseInlineMarkdown(
  String text,
  TextStyle base, {
  required DshColors colors,
  required ThemeData theme,
}) {
  final List<InlineSpan> spans = <InlineSpan>[];
  final StringBuffer buf = StringBuffer();
  void flush() {
    if (buf.isNotEmpty) {
      spans.add(TextSpan(text: buf.toString(), style: base));
      buf.clear();
    }
  }

  int i = 0;
  while (i < text.length) {
    final String c = text[i];
    // 反斜杠转义
    if (c == '\\' && i + 1 < text.length) {
      buf.write(text[i + 1]);
      i += 2;
      continue;
    }
    // 行内代码
    if (c == '`') {
      final int end = text.indexOf('`', i + 1);
      if (end > i + 1) {
        flush();
        spans.add(TextSpan(
          text: text.substring(i + 1, end),
          style: base.copyWith(
            fontFamily: 'monospace',
            backgroundColor: colors.codeWellBg,
            color: colors.codeWellFg,
          ),
        ));
        i = end + 1;
        continue;
      }
    }
    // 粗体 / 删除线
    if (i + 1 < text.length && ((c == '*' && text[i + 1] == '*') || (c == '_' && text[i + 1] == '_'))) {
      final String delim = text.substring(i, i + 2);
      final int end = text.indexOf(delim, i + 2);
      if (end > i + 2) {
        flush();
        spans.addAll(parseInlineMarkdown(
          text.substring(i + 2, end),
          base.copyWith(fontWeight: FontWeight.w700),
          colors: colors,
          theme: theme,
        ));
        i = end + 2;
        continue;
      }
    }
    if (c == '~' && i + 1 < text.length && text[i + 1] == '~') {
      final int end = text.indexOf('~~', i + 2);
      if (end > i + 2) {
        flush();
        spans.addAll(parseInlineMarkdown(
          text.substring(i + 2, end),
          base.copyWith(decoration: TextDecoration.lineThrough),
          colors: colors,
          theme: theme,
        ));
        i = end + 2;
        continue;
      }
    }
    // 斜体
    if (c == '*' || c == '_') {
      final int end = text.indexOf(c, i + 1);
      if (end > i + 1 && !text.substring(i + 1, end).contains('\n')) {
        flush();
        spans.addAll(parseInlineMarkdown(
          text.substring(i + 1, end),
          base.copyWith(fontStyle: FontStyle.italic),
          colors: colors,
          theme: theme,
        ));
        i = end + 1;
        continue;
      }
    }
    // 链接 [文字](url) —— 手表上只显示文字（链接色 + 下划线），不做跳转
    if (c == '[') {
      final int closeText = text.indexOf(']', i + 1);
      if (closeText > i + 1 && closeText + 1 < text.length && text[closeText + 1] == '(') {
        final int closeUrl = text.indexOf(')', closeText + 2);
        if (closeUrl > closeText + 2) {
          flush();
          final String label = text.substring(i + 1, closeText);
          spans.add(TextSpan(
            text: label.isEmpty ? text.substring(closeText + 2, closeUrl) : label,
            style: base.copyWith(color: theme.colorScheme.primary, decoration: TextDecoration.underline),
          ));
          i = closeUrl + 1;
          continue;
        }
      }
    }
    buf.write(c);
    i++;
  }
  flush();
  return spans;
}

/// Markdown 渲染视图：放到外部 SingleChildScrollView 里用（自身不滚动）。
class MarkdownView extends StatelessWidget {
  const MarkdownView({super.key, required this.source, this.round = true});

  final String source;
  final bool round;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DshColors colors = DshColors.of(context);
    final List<MdBlock> blocks = parseMarkdown(source);
    final double base = round ? 9.5 : 10.5;
    final TextStyle body = TextStyle(
      fontSize: base,
      height: 1.45,
      color: theme.colorScheme.onSurface,
      decoration: TextDecoration.none,
    );
    final List<Widget> out = <Widget>[];
    for (final MdBlock b in blocks) {
      out.add(_block(context, b, base, body, theme, colors));
      out.add(const SizedBox(height: 5));
    }
    if (out.isEmpty) {
      out.add(Text('（空文件）', style: body.copyWith(color: colors.textTertiary)));
    }
    return Padding(
      padding: const EdgeInsets.only(right: 2, bottom: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: out),
    );
  }

  Widget _block(BuildContext context, MdBlock b, double base, TextStyle body, ThemeData theme, DshColors colors) {
    switch (b) {
      case MdHeading(:final int level, :final String text):
        final double size = switch (level) {
          1 => base * 1.55,
          2 => base * 1.38,
          3 => base * 1.22,
          4 => base * 1.1,
          _ => base,
        };
        return Padding(
          padding: EdgeInsets.only(top: level <= 2 ? 4 : 2, bottom: level <= 2 ? 2 : 0),
          child: Text.rich(
            TextSpan(children: parseInlineMarkdown(text, body.copyWith(fontSize: size, fontWeight: FontWeight.w700), colors: colors, theme: theme)),
            textAlign: TextAlign.left,
          ),
        );
      case MdParagraph(:final String text):
        return Text.rich(TextSpan(children: parseInlineMarkdown(text, body, colors: colors, theme: theme)));
      case MdCodeBlock(:final String code, :final String? lang):
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (lang != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(lang, style: TextStyle(fontSize: base * 0.8, color: colors.textTertiary, decoration: TextDecoration.none)),
              ),
            Container(
              decoration: BoxDecoration(
                color: colors.codeWellBg,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: colors.codeWellBorder, width: 0.6),
              ),
              padding: const EdgeInsets.all(5),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Text(
                  code,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: base * 0.92,
                    height: 1.35,
                    color: colors.codeWellFg,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            ),
          ],
        );
      case MdQuoteBlock(:final String text):
        return Container(
          decoration: BoxDecoration(border: Border(left: BorderSide(color: theme.colorScheme.primary, width: 2))),
          padding: const EdgeInsets.only(left: 6, top: 1, bottom: 1),
          child: Text.rich(
            TextSpan(children: parseInlineMarkdown(text, body.copyWith(color: colors.textTertiary), colors: colors, theme: theme)),
          ),
        );
      case MdListBlock(:final List<MdListItem> items):
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            for (final MdListItem it in items)
              Padding(
                padding: EdgeInsets.only(left: 4 + it.level * 9.0, bottom: 2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    SizedBox(
                      width: it.marker == '•' ? 9 : 15,
                      child: Text(
                        it.marker,
                        style: body.copyWith(color: colors.textTertiary, fontWeight: FontWeight.w600),
                      ),
                    ),
                    Expanded(
                      child: Text.rich(TextSpan(children: parseInlineMarkdown(it.text, body, colors: colors, theme: theme))),
                    ),
                  ],
                ),
              ),
          ],
        );
      case MdHorizontalRule():
        return Container(height: 0.8, margin: const EdgeInsets.symmetric(vertical: 2), color: theme.colorScheme.outlineVariant);
      case MdTableBlock(:final List<String> header, :final List<List<String>> rows):
        return MdTableView(header: header, rows: rows, round: round);
    }
  }
}

/// 表格渲染：表头加粗+底色，边框，隔行底色；窄屏横向滚动。
/// 84：之前用 Flutter 的 Table 放在横向 SingleChildScrollView（宽度无界）里会抛异常（整条消息变灰块），
/// 现在改成 Column + Row 固定列宽自绘，不再依赖 Table。
class MdTableView extends StatelessWidget {
  const MdTableView({super.key, required this.header, required this.rows, this.round = true, this.scrollable = true});

  final List<String> header;
  final List<List<String>> rows;
  final bool round;
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DshColors colors = DshColors.of(context);
    final double base = round ? 8.5 : 9.5;
    final int cols = <int>[header.length, ...rows.map((List<String> r) => r.length)].fold<int>(0, math.max);
    if (cols == 0) return const SizedBox.shrink();
    final List<int> maxLen = List<int>.filled(cols, 2);
    void scan(List<String> row) {
      for (int c = 0; c < cols && c < row.length; c++) {
        if (row[c].length > maxLen[c]) maxLen[c] = row[c].length;
      }
    }

    scan(header);
    for (final List<String> r in rows) {
      scan(r);
    }
    final double charW = base * 0.62;
    final List<double> widths = <double>[
      for (final int n in maxLen) math.max(18.0, math.min(n, 26) * charW + 8),
    ];
    final Color borderColor = colors.textTertiary.withValues(alpha: 0.45);

    Widget cell(String text, double w, bool isHeader, int rowIndex) {
      return Container(
        width: w,
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
        decoration: BoxDecoration(
          color: isHeader ? colors.codeWellHeader : (rowIndex.isOdd ? colors.codeWellBg.withValues(alpha: 0.5) : Colors.transparent),
          border: Border(
            right: BorderSide(color: borderColor, width: 0.5),
            bottom: BorderSide(color: borderColor, width: 0.5),
          ),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: base,
            height: 1.25,
            fontWeight: isHeader ? FontWeight.w700 : FontWeight.w400,
            color: isHeader ? colors.codeWellFg : theme.colorScheme.onSurface,
            decoration: TextDecoration.none,
          ),
        ),
      );
    }

    Widget makeRow(List<String> cells, bool isHeader, int index) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (int c = 0; c < cols; c++) cell(c < cells.length ? cells[c] : '', widths[c], isHeader, index),
        ],
      );
    }

    final Widget table = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        makeRow(header, true, 0),
        for (int r = 0; r < rows.length; r++) makeRow(rows[r], false, r),
      ],
    );

    final Widget framed = Container(
      decoration: BoxDecoration(
        border: Border.all(color: borderColor, width: 0.6),
        borderRadius: BorderRadius.circular(3),
      ),
      clipBehavior: Clip.antiAlias,
      child: table,
    );
    if (!scrollable) return framed;
    return SingleChildScrollView(scrollDirection: Axis.horizontal, child: framed);
  }
}

/// 简单 CSV/TSV 解析（支持双引号包裹与 "" 转义）。
List<List<String>> parseDelimited(String text, String delimiter) {
  final List<List<String>> rows = <List<String>>[];
  for (final String rawLine in text.replaceAll('\r\n', '\n').split('\n')) {
    if (rawLine.trim().isEmpty) continue;
    final List<String> cells = <String>[];
    final StringBuffer cur = StringBuffer();
    bool quoted = false;
    int i = 0;
    while (i < rawLine.length) {
      final String ch = rawLine[i];
      if (quoted) {
        if (ch == '"') {
          if (i + 1 < rawLine.length && rawLine[i + 1] == '"') {
            cur.write('"');
            i += 2;
            continue;
          }
          quoted = false;
          i++;
          continue;
        }
        cur.write(ch);
        i++;
        continue;
      }
      if (ch == '"' && cur.isEmpty) {
        quoted = true;
        i++;
        continue;
      }
      if (ch == delimiter) {
        cells.add(cur.toString().trim());
        cur.clear();
        i++;
        continue;
      }
      cur.write(ch);
      i++;
    }
    cells.add(cur.toString().trim());
    rows.add(cells);
  }
  return rows;
}
