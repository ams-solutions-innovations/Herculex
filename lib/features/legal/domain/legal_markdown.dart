import 'dart:convert';

/// One block of a legal document.
///
/// The documents in `docs/` use a small Markdown subset: `#` headings,
/// paragraphs, `*`/`-` bullets, numbered items, `---` rules, and `**bold**`
/// and `[label](target)` inline. Parsing just that keeps the app free of a
/// Markdown rendering dependency for two static pages.
sealed class LegalBlock {
  const LegalBlock();
}

class LegalHeading extends LegalBlock {
  const LegalHeading(this.level, this.text);

  final int level;
  final String text;
}

class LegalParagraph extends LegalBlock {
  const LegalParagraph(this.text);

  /// May contain `\n` where the source line ended in two spaces.
  final String text;
}

class LegalListItem extends LegalBlock {
  const LegalListItem(this.text, {this.marker = '•'});

  final String text;

  /// `•` for bullets, `1.`, `2.`, … for numbered items.
  final String marker;
}

class LegalRule extends LegalBlock {
  const LegalRule();
}

/// A run of inline text, bold or plain.
class LegalRun {
  const LegalRun(this.text, {this.bold = false});

  final String text;
  final bool bold;
}

final _heading = RegExp(r'^(#{1,6})\s+(.*)$');
final _bullet = RegExp(r'^\s*[*-]\s+(.*)$');
final _numbered = RegExp(r'^\s*(\d+)\.\s+(.*)$');
final _rule = RegExp(r'^\s*(-{3,}|\*{3,}|_{3,})\s*$');
final _link = RegExp(r'\[([^\]]+)\]\(([^)]+)\)');

List<LegalBlock> parseLegalMarkdown(String source) {
  final blocks = <LegalBlock>[];
  final paragraph = StringBuffer();

  void flushParagraph() {
    final text = paragraph.toString().trim();
    paragraph.clear();
    if (text.isNotEmpty) blocks.add(LegalParagraph(text));
  }

  for (final raw in const LineSplitter().convert(source)) {
    final hardBreak = raw.endsWith('  ');
    final line = raw.trim();
    if (line.isEmpty) {
      flushParagraph();
      continue;
    }
    if (_rule.hasMatch(line)) {
      flushParagraph();
      blocks.add(const LegalRule());
      continue;
    }
    final heading = _heading.firstMatch(line);
    if (heading != null) {
      flushParagraph();
      blocks.add(LegalHeading(heading[1]!.length, heading[2]!.trim()));
      continue;
    }
    final bullet = _bullet.firstMatch(line);
    if (bullet != null) {
      flushParagraph();
      blocks.add(LegalListItem(bullet[1]!.trim()));
      continue;
    }
    final numbered = _numbered.firstMatch(line);
    if (numbered != null) {
      flushParagraph();
      blocks.add(LegalListItem(numbered[2]!.trim(), marker: '${numbered[1]}.'));
      continue;
    }
    final text = paragraph.toString();
    if (text.isNotEmpty && !text.endsWith('\n')) paragraph.write(' ');
    paragraph.write(line);
    if (hardBreak) paragraph.write('\n');
  }
  flushParagraph();
  return blocks;
}

/// Splits [text] into bold and plain runs.
///
/// A link to another bundled document (a relative target) keeps only its
/// label; an external link keeps its address in brackets so it can still be
/// read and typed.
List<LegalRun> parseLegalInline(String text) {
  final plain = text.replaceAllMapped(_link, (m) {
    final target = m[2]!;
    final external =
        target.startsWith('http://') ||
        target.startsWith('https://') ||
        target.startsWith('mailto:');
    return external ? '${m[1]} ($target)' : m[1]!;
  });
  final parts = plain.split('**');
  return [
    for (var i = 0; i < parts.length; i++)
      if (parts[i].isNotEmpty) LegalRun(parts[i], bold: i.isOdd),
  ];
}
