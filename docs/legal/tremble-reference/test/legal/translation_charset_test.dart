import 'package:flutter_test/flutter_test.dart';
import 'package:tremble/src/core/translations.dart';

/// Guards against typos that introduce a letter no shipped locale uses.
///
/// WHY THIS EXISTS. Session 149 wrote `készþléked` for `készüléked` into the
/// Hungarian map. Nothing in the suite could see it: `flutter analyze` sees a
/// valid string, the key-presence guards see a present key, and the retention
/// guards see the stem they ask for. It was caught by re-reading the diff,
/// which is not a control.
///
/// `þ` is U+00FE — a Latin letter, so it sits in the same Unicode block as the
/// diacritics these locales legitimately use, and it is not in any of their
/// alphabets. That is the property this test checks: every Latin-Extended
/// letter in a locale's copy must belong to that locale's alphabet.
///
/// WHAT THIS DOES NOT CATCH, and do not read a green as covering:
///   * a typo made of plain ASCII letters (`teh`, `form`/`from`)
///   * a correctly-spelled word that is the wrong word
///   * grammar, register, or a mistranslation that means something else
///   * copy that is fluent and false — that is the retention guards' job
/// Only a speaker of the language can clear those. This closes exactly one
/// mechanical hole: a character that cannot occur in the language at all.
void main() {
  /// Non-ASCII letters each locale's orthography actually uses.
  const alphabets = <String, String>{
    'en': '',
    'sl': 'čšžČŠŽ',
    'de': 'äöüßÄÖÜ',
    'it': 'àèéìíîòóùúÀÈÉÌÍÒÓÙÚ',
    'fr': 'àâäçèéêëîïôöùûüÿœæÀÂÄÇÈÉÊËÎÏÔÖÙÛÜŸŒÆ',
    'hr': 'čćđšžČĆĐŠŽ',
    'sr': 'čćđšžČĆĐŠŽ',
    'hu': 'áéíóöőúüűÁÉÍÓÖŐÚÜŰ',
    // Spanish: acute vowels, ü (güe/güi), ñ; ¿ ¡ are punctuation (excluded below).
    'es': 'áéíóúüñÁÉÍÓÚÜÑ',
  };

  /// Latin-1 Supplement + Latin Extended-A/B letters. Deliberately excludes
  /// punctuation and symbols (em dash, ellipsis, arrows, emoji) — those are
  /// shared across locales and are not spelling.
  /// U+00D7 MULTIPLICATION SIGN and U+00F7 DIVISION SIGN sit inside the
  /// Latin-1 Supplement block for historical reasons but are mathematical
  /// operators, not letters. "~150 x 100 m" uses the first one legitimately in
  /// every locale.
  const nonLetters = <int>{0x00D7, 0x00F7};

  bool isLatinExtendedLetter(int c) =>
      c >= 0x00C0 && c <= 0x024F && !nonLetters.contains(c);

  final codes = availableLanguages.map((l) => l['code']!).toList();

  test('every shipped locale has an alphabet registered', () {
    // Guards the guard: a 9th locale must not be checked against nothing.
    expect(
      codes.toSet().difference(alphabets.keys.toSet()),
      isEmpty,
      reason: 'A locale ships with no alphabet, so its copy is unchecked.',
    );
  });

  test('no locale uses a letter outside its own alphabet', () {
    final offenders = <String>[];

    for (final code in codes) {
      final allowed = alphabets[code]!.runes.toSet();
      for (final key in translationKeysFor(code)) {
        final value = t(key, code);
        final seen = <int>{};
        for (final rune in value.runes) {
          if (!isLatinExtendedLetter(rune)) continue;
          if (allowed.contains(rune)) continue;
          if (!seen.add(rune)) continue;
          offenders.add(
            '$code/$key — "${String.fromCharCode(rune)}" '
            '(U+${rune.toRadixString(16).toUpperCase().padLeft(4, '0')}) '
            'is not in the $code alphabet: $value',
          );
        }
      }
    }

    expect(
      offenders,
      isEmpty,
      reason: 'A letter that cannot occur in this language is a typo.\n'
          '${offenders.join('\n')}',
    );
  });
}
