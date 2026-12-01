import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// The Terms must not promise a fixed price. Prices differ by country (the
// store adds each country's tax), so §7 says the store shows the price before
// purchase. Both files are the same text: the working copy and the one pasted
// into the published page.
//
// Copy is wrapped at ~90 columns, so a line scan would miss a sentence that
// breaks across lines. Whitespace is collapsed before matching.
void main() {
  const files = [
    'docs/legal/terms-of-service.md',
    'docs/legal/PUBLISH-terms-of-service.md',
  ];

  const enFirstSentence =
      'Prices are shown in the App Store or Google Play before you buy, '
      'including any taxes that apply.';
  const slFirstSentence =
      'Cene so pred nakupom prikazane v trgovini App Store ali Google Play '
      'in vključujejo vse veljavne davke.';

  String flat(String path) =>
      File(path).readAsStringSync().replaceAll(RegExp(r'\s+'), ' ');

  /// One price paragraph, whitespace collapsed: from its bold label to the
  /// blank line after it. Failing loudly if it is missing keeps the checks
  /// below from passing on an empty string.
  String paragraph(String path, String label) {
    final match = RegExp('\\*\\*$label:\\*\\*[\\s\\S]*?\\n\\n')
        .firstMatch(File(path).readAsStringSync());
    expect(match, isNotNull, reason: '$path has no **$label:** paragraph');
    return match!.group(0)!.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  // Any form of a fixed amount or a tax surcharge.
  final amount = RegExp(r'[€$£]|\bEUR\b|\bUSD\b|\d[.,]\d{2}');
  const surcharges = [
    'plus VAT',
    'excluding VAT',
    'ex VAT',
    'brez DDV',
    'plus DDV',
  ];

  for (final path in files) {
    group(path, () {
      test('states no euro amount anywhere', () {
        expect(flat(path), isNot(contains('€')));
      });

      test('says in English that the store shows the price', () {
        final english = paragraph(path, 'Pricing');
        expect(english, contains(enFirstSentence));
        expect(english, isNot(contains(amount)),
            reason: 'the English price paragraph states an amount');
        for (final phrase in surcharges) {
          expect(english, isNot(contains(phrase)));
        }
      });

      test('says in Slovenian that the store shows the price', () {
        final slovenian = paragraph(path, 'Cene');
        expect(slovenian, contains(slFirstSentence));
        expect(slovenian, isNot(contains(amount)),
            reason: 'the Slovenian price paragraph states an amount');
        for (final phrase in surcharges) {
          expect(slovenian, isNot(contains(phrase)));
        }
      });

      test('no longer promises a flat "all prices include VAT"', () {
        final text = flat(path);
        expect(text, isNot(contains('All prices include applicable VAT')));
        expect(text, isNot(contains('Vse cene vključujejo veljavni DDV')));
      });
    });
  }
}
