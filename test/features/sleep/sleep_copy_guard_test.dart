import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_claim_guard.dart';

/// Words a sleep screen must not use: they claim a medical or hormonal effect
/// the app cannot measure (spec §5).
final _banned = RegExp(
  r'\b(?:injur\w*|growth hormone|HGH|cortisol|clinical\w*|deprivation|CNS)\b',
  caseSensitive: false,
);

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

void main() {
  test('no sleep string mentions injury, hormones or clinical claims', () {
    final hits = <String>[];
    final files = Directory('lib/features/sleep')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        // The guard lists the banned wording on purpose (D12).
        .where((f) => !f.path.endsWith('sleep_claim_guard.dart'));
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

  test('the scan sees adjacent literals as one string', () {
    expect(_literals("const a = 'grow' 'th hormone';").toList(), [
      'growth hormone',
    ]);
    expect(_literals("final x = ['a', 'b'];").toList(), ['a', 'b']);
    expect(_literals("// 'cortisol' in a comment\nfinal x = 1;"), isEmpty);
  });
}
