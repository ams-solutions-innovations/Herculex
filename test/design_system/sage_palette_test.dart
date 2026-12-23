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
    expect(a.background, const Color(0xFFF6F7F3));
    expect(
      HxColors.of(
        Brightness.dark,
        AppColorTheme.pinky,
        HxDesign.sage,
      ).background,
      const Color(0xFF0B0E0D),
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
        p.secondary,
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

  test('sage onPrimary reads on every accent fill', () {
    for (final b in Brightness.values) {
      final p = HxColors.of(b, AppColorTheme.classicBlue, HxDesign.sage);
      for (final (name, fill) in [
        ('primary', p.primary),
        ('danger', p.danger),
        ('success', p.success),
        ('warning', p.warning),
        ('domainRecovery', p.domainRecovery),
        ('domainNutrition', p.domainNutrition),
        ('macroFatText', p.macroFatText),
      ]) {
        expect(
          contrast(p.onPrimary, fill),
          greaterThanOrEqualTo(4.5),
          reason: 'onPrimary on $name, $b',
        );
      }
      expect(
        contrast(p.onSurface, p.primaryContainer),
        greaterThanOrEqualTo(4.5),
        reason: 'onSurface on primaryContainer, $b',
      );
    }
  });
}
