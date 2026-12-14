import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_claim_guard.dart';

/// Words a sleep screen must not use: they claim a medical or hormonal effect
/// the app cannot measure (spec §5).
final _banned = RegExp(
  r'\b(?:injur\w*|growth hormone|HGH|cortisol|clinical\w*|deprivation|CNS)\b',
  caseSensitive: false,
);

/// Engine words that tell the person reading a screen nothing.
final _jargon = RegExp(
  r'\b(?:bands?|deviations?|baselines?|findings?|possibilit(?:y|ies))\b',
  caseSensitive: false,
);

final _newScreen = RegExp(r'^(?:brief_|trend_|insights_|swap_day_)');

/// `${...}` and `$name`: code inside a string, not words on the screen.
final _interpolation = RegExp(r'\$\{[^}]*\}?|\$\w+');

/// `\n` and `\t` as written in source: left in, the letter would glue to the
/// next word and hide it from the match.
final _escape = RegExp(r'\\[nt]');

/// A quoted string literal, one line, either quote.
final _literal = RegExp(
  r"'(?:[^'\\\n]|\\.)*'|"
  r'"(?:[^"\\\n]|\\.)*"',
);

/// The text of every string literal in [source], with adjacent literals
/// (`'a ' 'b'`) joined into one, as the compiler does.
Iterable<String> _literals(String source) sync* {
  final code = [
    for (final line in source.split('\n'))
      if (!line.trimLeft().startsWith('//')) line,
  ].join('\n');
  final buffer = StringBuffer();
  var end = -1;
  for (final m in _literal.allMatches(code)) {
    final between = end < 0 ? null : code.substring(end, m.start);
    if (between != null && between.trim().isNotEmpty) {
      yield buffer.toString();
      buffer.clear();
    }
    final text = m.group(0)!;
    buffer.write(text.substring(1, text.length - 1));
    end = m.end;
  }
  if (buffer.isNotEmpty) yield buffer.toString();
}

/// The `.dart` files under [root], without the exFAT drive's `._` metadata.
Iterable<File> _sources(String root) => Directory(root)
    .listSync(recursive: true)
    .whereType<File>()
    .where((f) => f.path.endsWith('.dart'))
    .where((f) => !f.uri.pathSegments.last.startsWith('._'));

void main() {
  test('no sleep string mentions injury, hormones or clinical claims', () {
    final hits = <String>[];
    final files = [
      // The guard lists the banned wording on purpose (D12).
      ..._sources(
        'lib/features/sleep',
      ).where((f) => !f.path.endsWith('sleep_claim_guard.dart')),
      // The daily brief talks about sleep too.
      ..._sources('lib/features/analytics/domain/daily_brief'),
    ];
    for (final file in files) {
      for (final text in _literals(file.readAsStringSync())) {
        final banned = _banned.firstMatch(text)?.group(0);
        final claim = SleepClaimGuard.firstViolation([text]);
        if (banned != null || claim != null) {
          hits.add('${file.path}: "${banned ?? claim}" in "$text"');
        }
      }
    }
    expect(hits, isEmpty, reason: hits.join('\n'));
  });

  test('no sleep, labs or insights screen uses engine words', () {
    final hits = <String>[];
    final files = [
      for (final root in [
        'lib/features/sleep/presentation',
        'lib/features/labs/presentation',
        'lib/features/analytics/domain/daily_brief',
      ])
        ..._sources(root),
      // The Insights screens. The charts they carry over are not rewritten.
      ..._sources(
        'lib/features/analytics/presentation',
      ).where((f) => _newScreen.hasMatch(f.uri.pathSegments.last)),
    ];
    for (final file in files) {
      for (final text in _literals(file.readAsStringSync())) {
        final words = text
            .replaceAll(_interpolation, ' ')
            .replaceAll(_escape, ' ');
        final word = _jargon.firstMatch(words)?.group(0);
        if (word != null) hits.add('${file.path}: "$word" in "$text"');
      }
    }
    expect(hits, isEmpty, reason: hits.join('\n'));
  });

  test('the scan sees adjacent literals as one string', () {
    expect(_literals("const a = 'grow' 'th hormone';").toList(), [
      'growth hormone',
    ]);
    expect(_literals("final x = ['a', 'b'];").toList(), ['a', 'b']);
    expect(_literals("// 'cortisol' in a comment\nfinal x = 1;"), isEmpty);
  });
}
