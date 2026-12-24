import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The two Standard font names. A style that names one keeps it in every
/// design; read `context.hxLook.fontBody` / `fontDisplay` instead.
final _oldFont = RegExp(
  r"AppTheme\.font(Body|Display)|'(SpaceGrotesk|Manrope)'",
);

/// Where the names are defined.
const _definitions = [
  'design_system/theme/app_theme.dart',
  'design_system/tokens/hx_look.dart',
];

void main() {
  test('no screen names a Standard font', () {
    final found = <String>[];
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      if (_definitions.any(file.path.endsWith)) continue;
      final lines = file.readAsStringSync().split('\n');
      for (var i = 0; i < lines.length; i++) {
        if (_oldFont.hasMatch(lines[i])) {
          found.add('${file.path}:${i + 1}');
        }
      }
    }
    expect(found, isEmpty);
  });
}
