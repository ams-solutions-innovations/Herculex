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
      n.substitute(null, 'path', 'stroke', const Color(0xFF1C2B22)),
      night.onSurface,
    );
    // The same character at night: cream paper, dark detail, day colours.
    expect(
      n.substitute(null, 'path', 'fill', const Color(0xFFFBF7EF)),
      const Color(0xFFF4F0E6),
    );
    expect(
      n.substitute(null, 'path', 'fill', const Color(0xFF1C2B21)),
      const Color(0xFF101A14),
    );
    expect(
      n.substitute(null, 'path', 'fill', const Color(0xFFCFE3C8)),
      const Color(0xFF9BE3AE),
    );
  });

  test('alpha is ignored and unknown colours pass through', () {
    final m = HxDoodleColors.of(night, Brightness.dark);
    expect(
      m.substitute(null, 'path', 'fill', const Color(0x80CFE3C8)),
      const Color(0xFF9BE3AE),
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

  test('the blob is a white veil at night only', () {
    final n = HxDoodleColors.of(night, Brightness.dark);
    expect(
      n.substitute('blob', 'path', 'fill', const Color(0xFFCFE3C8)),
      const Color(0x26FFFFFF),
    );
    final d = HxDoodleColors.of(day, Brightness.light);
    expect(
      d.substitute('blob', 'path', 'fill', const Color(0xFFCFE3C8)),
      const Color(0xFF9BE3AE),
    );
  });

  test('ink reads on every fill by day (3:1)', () {
    final m = HxDoodleColors.of(day, Brightness.light);
    for (final k in HxDoodleColors.fillKeys) {
      expect(
        _contrast(day.onSurface, m[k]!),
        greaterThanOrEqualTo(3),
        reason: k.toRadixString(16),
      );
    }
  });

  test('at night detail ink reads on every fill (3:1)', () {
    final m = HxDoodleColors.of(night, Brightness.dark);
    for (final k in HxDoodleColors.fillKeys) {
      expect(
        _contrast(m[0x1C2B21]!, m[k]!),
        greaterThanOrEqualTo(3),
        reason: k.toRadixString(16),
      );
    }
  });

  test('at night line ink reads on the blob over every tile (3:1)', () {
    final m = HxDoodleColors.of(night, Brightness.dark);
    final veil = m.substitute('blob', 'path', 'fill', Colors.black);
    for (final under in [
      for (final b in HxBlock.values)
        if (b != HxBlock.hero) HxBlocks.night.fill(b),
      night.surfaceContainer,
    ]) {
      expect(
        _contrast(night.onSurface, Color.alphaBlend(veil, under)),
        greaterThanOrEqualTo(3),
        reason: '$under',
      );
    }
  });

  test('face features read against the face', () {
    for (final (hx, b) in [(day, Brightness.light), (night, Brightness.dark)]) {
      final m = HxDoodleColors.of(hx, b);
      expect(
        _contrast(m[0x1C2B21]!, m[0xFBF7EF]!),
        greaterThanOrEqualTo(3),
        reason: '$b',
      );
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
