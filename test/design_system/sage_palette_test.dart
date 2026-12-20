import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

double contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  test('sage ignores the colour theme', () {
    final a = HxColors.of(Brightness.light, AppColorTheme.pinky, HxDesign.sage);
    final b = HxColors.of(
      Brightness.light,
      AppColorTheme.oceanTeal,
      HxDesign.sage,
    );
    expect(identical(a, b), isTrue);
    expect(a.background, const Color(0xFFF3EDE1));
    expect(
      HxColors.of(
        Brightness.dark,
        AppColorTheme.pinky,
        HxDesign.sage,
      ).background,
      const Color(0xFF13221A),
    );
  });

  test('standard is unchanged', () {
    for (final t in AppColorTheme.values) {
      for (final b in Brightness.values) {
        expect(
          identical(HxColors.of(b, t), HxColors.of(b, t, HxDesign.standard)),
          isTrue,
        );
      }
    }
    expect(
      identical(
        HxColors.of(Brightness.dark, AppColorTheme.vividGreen),
        HxColors.vividGreenDark,
      ),
      isTrue,
    );
  });

  test('sage text tokens reach 4.5:1 on page and card', () {
    for (final b in Brightness.values) {
      final p = HxColors.of(b, AppColorTheme.classicBlue, HxDesign.sage);
      for (final fg in [
        p.onSurface,
        p.onSurfaceVariant,
        p.primaryText,
        p.macroFatText,
        p.danger,
        p.success,
        p.warning,
      ]) {
        expect(contrast(fg, p.background), greaterThanOrEqualTo(4.5));
        expect(contrast(fg, p.surfaceContainer), greaterThanOrEqualTo(4.5));
      }
      expect(contrast(p.onPrimary, p.primary), greaterThanOrEqualTo(4.5));
    }
  });
}
