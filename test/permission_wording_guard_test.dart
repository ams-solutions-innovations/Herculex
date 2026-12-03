// Source guard for App Store Guideline 5.1.1(iv).
//
// The button in front of a system permission prompt must not use the prompt's
// own verb or offer a way out. Our sister app was rejected for "Not now" and
// again for "Grant Permission" ("Use words like 'Continue' or 'Next'"). The
// second time, the earlier fix had covered one screen and missed three others,
// so this reads every source file.
//
// A phrase split over adjacent literals exists only in the built binary, so
// literals are joined before scanning; check the IPA too before a release.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

final _adjacent = RegExp(r"'\s*\n\s*'");
final _literal = RegExp(r"'((?:[^'\\\n]|\\.)*)'");
final _banned = RegExp(
  r'^(grant\b.*|allow|allow (access|location|camera|microphone|notifications|'
  r'contacts|calendar|health).*)$',
  caseSensitive: false,
);

List<String> bannedLabels(String source) => [
  for (final m in _literal.allMatches(source.replaceAll(_adjacent, '')))
    if (_banned.hasMatch(m.group(1)!.trim())) m.group(1)!,
];

void main() {
  test('the scanner catches the labels that were rejected', () {
    expect(bannedLabels("Text('Grant Permission')"), isNotEmpty);
    expect(bannedLabels("Text('GRANT CAMERA ACCESS')"), isNotEmpty);
    expect(bannedLabels("ctaLabel: 'Allow'"), isNotEmpty);
    expect(bannedLabels("Text('Allow '\n    'Location')"), isNotEmpty);
  });

  test('it leaves other uses of the words alone', () {
    expect(bannedLabels("Text('Allow photo analysis')"), isEmpty);
    expect(bannedLabels("Text('Allow optional AI explanations')"), isEmpty);
    expect(bannedLabels("Text('Allow 48 hours between sessions')"), isEmpty);
    expect(bannedLabels("Text('Already allowed')"), isEmpty);
  });

  test('no screen in lib/ asks for a permission with a rejected label', () {
    final offenders = <String>[
      for (final file in Directory(
        'lib',
      ).listSync(recursive: true).whereType<File>())
        if (file.path.endsWith('.dart') &&
            !file.uri.pathSegments.last.startsWith('._'))
          for (final label in bannedLabels(file.readAsStringSync()))
            '${file.path}: "$label"',
    ];
    expect(offenders, isEmpty);
  });
}
