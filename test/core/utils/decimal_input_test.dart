import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/core/utils/decimal_input.dart';

/// The Slovenian keyboard types a comma. A field that dropped it saved 92,2
/// as 922.
void main() {
  group('parseDecimal', () {
    test('reads a comma or a point', () {
      expect(parseDecimal('92,2'), 92.2);
      expect(parseDecimal('92.2'), 92.2);
      expect(parseDecimal(' 92,2 '), 92.2);
      expect(parseDecimal(',5'), 0.5);
      expect(parseDecimal('92'), 92);
      expect(parseDecimal('92,'), 92);
    });

    test('refuses two separators and what is not a number', () {
      for (final text in ['92,,2', '1,234.5', '', ',', 'abc']) {
        expect(parseDecimal(text), isNull, reason: '"$text"');
      }
    });
  });

  group('DecimalInputFormatter', () {
    String type(String before, String after) => const DecimalInputFormatter()
        .formatEditUpdate(
          TextEditingValue(text: before),
          TextEditingValue(text: after),
        )
        .text;

    test('turns a comma into a point', () {
      expect(type('92', '92,'), '92.');
      expect(type('', ','), '.');
    });

    test('keeps one separator', () {
      expect(type('92.', '92.,'), '92.');
      expect(type('92.2', '92.2.'), '92.2');
    });

    test('takes digits only, and lets the field be cleared', () {
      expect(type('9', '9a'), '9');
      expect(type('9', '-9'), '9');
      expect(type('9', ''), '');
    });
  });
}
