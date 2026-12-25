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
        // The quiet grey is text in about 45 files.
        p.tertiary,
        // Still used as text in places the ink swap does not reach.
        p.warning,
      ]) {
        expect(contrast(fg, p.background), greaterThanOrEqualTo(4.5));
        expect(contrast(fg, p.surfaceContainer), greaterThanOrEqualTo(4.5));
      }
      expect(contrast(p.onPrimary, p.primary), greaterThanOrEqualTo(4.5));
    }
  });

  test('sage warning is a clear orange by day, not brown, and reads as a '
      'shape on the page, a card and every tile', () {
    final p = HxColors.of(
      Brightness.light,
      AppColorTheme.classicBlue,
      HxDesign.sage,
    );
    final hsl = HSLColor.fromColor(p.warning);
    // Brown is a dark orange: this one stays saturated and bright.
    expect(hsl.hue, inInclusiveRange(10, 40));
    expect(hsl.saturation, greaterThan(0.7));
    expect(hsl.lightness, greaterThan(0.38));
    for (final paper in [
      p.background,
      p.surfaceContainer,
      for (final block in HxBlock.values)
        if (block != HxBlock.hero) HxBlocks.day.fill(block),
    ]) {
      expect(contrast(p.warning, paper), greaterThanOrEqualTo(3));
    }
  });

  test('sage onPrimary reads on every accent fill', () {
    for (final b in Brightness.values) {
      final p = HxColors.of(b, AppColorTheme.classicBlue, HxDesign.sage);
      for (final (name, fill) in [
        ('primary', p.primary),
        ('danger', p.danger),
        ('success', p.success),
        ('domainRecovery', p.domainRecovery),
        ('domainNutrition', p.domainNutrition),
        ('macroFatText', p.macroFatText),
        ('warning', p.warning),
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
