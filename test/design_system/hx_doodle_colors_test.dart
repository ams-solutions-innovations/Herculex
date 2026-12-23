import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/components/hx_doodle/hx_doodle_colors.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  final day = HxColors.of(
    Brightness.light,
    AppColorTheme.classicBlue,
    HxDesign.sage,
  );
  final night = HxColors.of(
    Brightness.dark,
    AppColorTheme.classicBlue,
    HxDesign.sage,
  );

  test('ink, paper, clay and forest come from the palette', () {
    final m = HxDoodleColors.of(day, Brightness.light);
    expect(
      m.substitute(null, 'path', 'stroke', const Color(0xFF1C2B22)),
      day.onSurface,
    );
    expect(
      m.substitute(null, 'path', 'fill', const Color(0xFFFBF7EF)),
      day.surfaceContainer,
    );
    final n = HxDoodleColors.of(night, Brightness.dark);
    expect(
      n.substitute(null, 'path', 'fill', const Color(0xFFFBF7EF)),
      night.surfaceVariant,
    );
    expect(
      n.substitute(null, 'path', 'fill', const Color(0xFFCFE3C8)),
      const Color(0xFF178048),
    );
  });

  test('alpha is ignored and unknown colours pass through', () {
    final m = HxDoodleColors.of(night, Brightness.dark);
    expect(
      m.substitute(null, 'path', 'fill', const Color(0x80CFE3C8)),
      const Color(0xFF178048),
    );
    expect(
      m.substitute(null, 'path', 'fill', const Color(0xFF123456)),
      const Color(0xFF123456),
    );
  });

  test('equal palettes give equal mappers', () {
    expect(
      HxDoodleColors.of(day, Brightness.light),
      HxDoodleColors.of(day, Brightness.light),
    );
    expect(
      HxDoodleColors.of(day, Brightness.light) ==
          HxDoodleColors.of(night, Brightness.dark),
      isFalse,
    );
  });

  test('ink reads on every fill in both palettes (3:1)', () {
    for (final (hx, b) in [(day, Brightness.light), (night, Brightness.dark)]) {
      final m = HxDoodleColors.of(hx, b);
      for (final k in HxDoodleColors.fillKeys) {
        expect(
          _contrast(hx.onSurface, m[k]!),
          greaterThanOrEqualTo(3),
          reason: '$b ${k.toRadixString(16)}',
        );
      }
    }
  });

  test('the detail ink is the line ink by day', () {
    final m = HxDoodleColors.of(day, Brightness.light);
    expect(
      m.substitute(null, 'path', 'fill', const Color(0xFF1C2B21)),
      m.substitute(null, 'path', 'fill', const Color(0xFF1C2B22)),
    );
    expect(HxDoodleColors.dayKeys, contains(0x1C2B21));
  });
}
