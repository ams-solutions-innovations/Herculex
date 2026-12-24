import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Every screen file under `lib/` is checked for hard-coded colours. A new
/// literal fails here: route it through `hxSwap` / `hxInk`, or, when the colour
/// is meant to be the same in every design, mark it `// fixed-colour: <reason>`
/// (or wrap a block in `// fixed-colour-start: <reason>` / `-end`).
final _literal = RegExp(
  r'(?<![A-Za-z0-9_])(Color\(0x|Color\.from(ARGB|RGBO)\(|Colors\.(?!transparent)[a-zA-Z])',
);

/// `"<line>: <code>"` for every literal colour in [source] with no excuse.
List<String> unswept(String source) {
  final lines = source.split('\n');
  final found = <String>[];
  var fixedBlock = false;
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (line.contains('// fixed-colour-start:')) fixedBlock = true;
    if (line.contains('// fixed-colour-end')) {
      fixedBlock = false;
      continue;
    }
    if (fixedBlock || line.trimLeft().startsWith('//')) continue;
    if (line.contains('// fixed-colour:')) continue;
    if (i > 0 && lines[i - 1].contains('// fixed-colour:')) continue;
    final window = lines.sublist(i < 3 ? 0 : i - 3, i + 1);
    if (window.any((l) => l.contains('hxSwap(') || l.contains('hxInk('))) {
      continue;
    }
    for (final _ in _literal.allMatches(line)) {
      found.add('${i + 1}: ${line.trim()}');
    }
  }
  return found;
}

void main() {
  test('flags a bare literal', () {
    expect(unswept('color: Colors.white,'), hasLength(1));
    expect(unswept('color: const Color(0xFF000000),'), hasLength(1));
    expect(unswept('color: Color.fromRGBO(0, 0, 0, 1),'), hasLength(1));
  });

  test('ignores AppColors and transparent', () {
    expect(unswept('color: AppColors.primary,'), isEmpty);
    expect(unswept('color: Colors.transparent,'), isEmpty);
  });

  test('excuses a comment line', () {
    expect(unswept('  // was Colors.white'), isEmpty);
  });

  test('excuses a swap on the line or up to three above', () {
    expect(unswept('c: context.hxInk(Colors.amber),'), isEmpty);
    expect(
      unswept('c: context.hxSwap(\n\n\n  Colors.white, (hx) => hx.onPrimary)'),
      isEmpty,
    );
    expect(
      unswept('c: context.hxSwap(\n\n\n\n  Colors.white, (hx) => hx.x)'),
      hasLength(1),
    );
  });

  test('excuses a marked line or the line below the marker', () {
    expect(unswept('c: Colors.black, // fixed-colour: scrim'), isEmpty);
    expect(unswept('// fixed-colour: scrim\nc: Colors.black,'), isEmpty);
    expect(
      unswept('// fixed-colour: scrim\nc: Colors.black,\nd: Colors.white,'),
      hasLength(1),
    );
  });

  test('excuses a marked block and nothing after it', () {
    expect(
      unswept(
        '// fixed-colour-start: plates\na: Colors.red,\n\n'
        'b: Colors.blue,\n// fixed-colour-end\nc: Colors.green,',
      ),
      ['6: c: Colors.green,'],
    );
  });

  test('every screen file is clean', () {
    final dirty = <String>[
      for (final f in Directory('lib').listSync(recursive: true))
        if (f is File &&
            f.path.endsWith('.dart') &&
            !f.path.endsWith('.g.dart') &&
            !f.path.contains('design_system/tokens/') &&
            !f.path.endsWith('theme/app_theme.dart') &&
            unswept(f.readAsStringSync()).isNotEmpty)
          f.path,
    ];
    expect(dirty, isEmpty);
  });

  // Dark ink on a success fill reads in Standard, not on Sage's forest green.
  // It is a named constant, so the literal scan above cannot see it.
  test('the finish button ink is swapped in sage', () {
    final found = <String>[];
    for (final file in Directory('lib/features').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final lines = file.readAsStringSync().split('\n');
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i].trimLeft();
        if (!line.contains('successInk')) continue;
        if (line.startsWith('//') || line.startsWith('const successInk')) {
          continue;
        }
        final window = lines.sublist(i < 3 ? 0 : i - 3, i + 1);
        if (window.any((l) => l.contains('hxSwap('))) continue;
        found.add('${file.path}:${i + 1}');
      }
    }
    expect(found, isEmpty);
  });
}
