import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/legal/domain/legal_markdown.dart';

void main() {
  group('parseLegalMarkdown', () {
    test('reads headings, paragraphs, bullets, numbered items and rules', () {
      final blocks = parseLegalMarkdown('''
# Privacy Policy for Herculex

Intro sentence one
continues here.

---

## 1. Data Minimization
* We do **not** collect your name.
- Second bullet
1. First step
''');

      expect(blocks, hasLength(7));
      expect(blocks[0], isA<LegalHeading>());
      expect((blocks[0] as LegalHeading).level, 1);
      expect((blocks[0] as LegalHeading).text, 'Privacy Policy for Herculex');
      expect(
        (blocks[1] as LegalParagraph).text,
        'Intro sentence one continues here.',
      );
      expect(blocks[2], isA<LegalRule>());
      expect((blocks[3] as LegalHeading).level, 2);
      expect(
        (blocks[4] as LegalListItem).text,
        'We do **not** collect your name.',
      );
      expect((blocks[4] as LegalListItem).marker, '•');
      expect((blocks[5] as LegalListItem).text, 'Second bullet');
      expect((blocks[6] as LegalListItem).marker, '1.');
      expect((blocks[6] as LegalListItem).text, 'First step');
    });

    test('a line ending in two spaces keeps its line break', () {
      final blocks = parseLegalMarkdown(
        '**Last Updated:** November 14, 2026  \n**Publisher:** AMS\n',
      );

      expect(
        (blocks.single as LegalParagraph).text,
        '**Last Updated:** November 14, 2026\n**Publisher:** AMS',
      );
    });
  });

  group('parseLegalInline', () {
    test('splits bold runs from plain text', () {
      final runs = parseLegalInline('We do **not** sell data.');

      expect(runs.map((r) => r.text), ['We do ', 'not', ' sell data.']);
      expect(runs.map((r) => r.bold), [false, true, false]);
    });

    test('a link to another bundled document keeps only its label', () {
      final runs = parseLegalInline(
        'Governed by our [Privacy Policy](./PRIVACY_POLICY.md).',
      );

      expect(runs.single.text, 'Governed by our Privacy Policy.');
    });

    test('an external link keeps its address so it can still be read', () {
      final runs = parseLegalInline('See [GDPR](https://eur-lex.europa.eu).');

      expect(runs.single.text, 'See GDPR (https://eur-lex.europa.eu).');
    });
  });
}
