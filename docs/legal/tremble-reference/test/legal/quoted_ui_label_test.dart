import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// D-93 — explanatory copy that quotes a navigational label must quote the
/// label the app actually shows, in the same locale.
///
/// The class of bug: an info body tells the user where to look ("your matches
/// appear in X"), naming a section by writing its label out as literal text.
/// Nothing connects that literal to the key the tab is rendered from, so the
/// moment either is retranslated the instruction points at a section that does
/// not exist under that name. Three instances have been found by hand — hr
/// `run_mode_info_body` said *Vašem trčanju* against a tab labelled *Tvoje
/// trčanje*, and sl `run_mode_info_body` / `event_mode_info_body` said *Tvojem
/// teku* / *Tvojem dogodku* against *Tvoj tek* / *Tvoj dogodek*.
///
/// The fix that keeps this readable in inflected languages is a carrier noun —
/// "v razdelku <Label>", "u odjeljku <Label>" — which takes the case and leaves
/// the label itself in the nominative, verbatim.
void main() {
  /// Explanatory string -> the label key it quotes.
  const quotes = <String, String>{
    'run_mode_info_body': 'section_your_run',
    'event_mode_info_body': 'section_your_event',
    'gym_mode_info_body': 'section_your_gym',
  };

  final source = File('lib/src/core/translations.dart').readAsStringSync();

  final localeStarts = RegExp(
    r"^\s*(?:static const Map<String, String> |')(\w{2})'?\s*[:=]\s*\{",
    multiLine: true,
  ).allMatches(source).toList();

  Map<String, Map<String, String>> parse() {
    final entry = RegExp(
      r"'([a-z0-9_]+)':\s*((?:'(?:[^'\\]|\\.)*'\s*)+),",
      dotAll: true,
    );
    final literal = RegExp(r"'((?:[^'\\]|\\.)*)'");
    final out = <String, Map<String, String>>{};
    for (var i = 0; i < localeStarts.length; i++) {
      final start = localeStarts[i].start;
      final end = i + 1 < localeStarts.length
          ? localeStarts[i + 1].start
          : source.length;
      final block = source.substring(start, end);
      final map = <String, String>{};
      for (final m in entry.allMatches(block)) {
        final value = literal
            .allMatches(m.group(2)!)
            .map((l) => l.group(1)!)
            .join()
            .replaceAll(r"\'", "'");
        map[m.group(1)!] = value;
      }
      out[localeStarts[i].group(1)!] = map;
    }
    return out;
  }

  final locales = parse();

  test('all eight locales were parsed', () {
    expect(locales.keys.toSet(),
        {'en', 'sl', 'de', 'it', 'fr', 'hr', 'sr', 'hu', 'es'});
  });

  for (final locale in locales.keys) {
    for (final pair in quotes.entries) {
      test('$locale: ${pair.key} quotes ${pair.value} verbatim', () {
        final body = locales[locale]![pair.key];
        final label = locales[locale]![pair.value];

        expect(body, isNotNull, reason: '$locale is missing ${pair.key}');
        expect(label, isNotNull, reason: '$locale is missing ${pair.value}');

        expect(
          body!.contains(label!),
          isTrue,
          reason: '$locale ${pair.key} tells the user to look in a section it '
              'names as literal text, but the tab is labelled "$label". '
              'Body: "$body". Use a carrier noun so the label can stay in the '
              'nominative — "v razdelku $label" / "u odjeljku $label" — '
              'rather than inflecting the label itself.',
        );
      });
    }
  }
}
