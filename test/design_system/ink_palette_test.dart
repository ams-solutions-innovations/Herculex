import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/watch/application/watch_palettes.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

HxColors _ink(Brightness b) =>
    HxColors.of(b, AppColorTheme.pinky, HxDesign.ink);

void main() {
  test('ink ignores the colour theme', () {
    for (final b in Brightness.values) {
      expect(
        identical(
          _ink(b),
          HxColors.of(b, AppColorTheme.oceanTeal, HxDesign.ink),
        ),
        isTrue,
      );
    }
    expect(_ink(Brightness.light).background, const Color(0xFFFFFFFF));
    expect(_ink(Brightness.dark).background, const Color(0xFF0B0B0C));
  });

  test('text tokens reach 4.5:1 on page and card', () {
    for (final b in Brightness.values) {
      final p = _ink(b);
      for (final fg in [
        p.onSurface,
        p.onSurfaceVariant,
        p.secondary,
        p.tertiary,
        p.primaryText,
        p.macroFatText,
        p.danger,
        p.success,
        p.warning,
      ]) {
        expect(_contrast(fg, p.background), greaterThanOrEqualTo(4.5));
        expect(_contrast(fg, p.surfaceContainer), greaterThanOrEqualTo(4.5));
      }
    }
  });

  test('onPrimary reads on every accent fill', () {
    for (final b in Brightness.values) {
      final p = _ink(b);
      for (final fill in [
        p.primary,
        p.danger,
        p.success,
        p.domainRecovery,
        p.domainNutrition,
        p.macroFatText,
        p.warning,
      ]) {
        expect(
          _contrast(p.onPrimary, fill),
          greaterThanOrEqualTo(4.5),
          reason: '$fill, $b',
        );
      }
    }
  });

  test('ink and captions read on every tile', () {
    for (final b in Brightness.values) {
      final p = _ink(b);
      final blocks = HxBlocks.of(HxDesign.ink, b);
      for (final block in HxBlock.values.where((v) => v != HxBlock.hero)) {
        for (final fg in [p.onSurface, p.onSurfaceVariant, p.secondary]) {
          expect(
            _contrast(fg, blocks.fill(block)),
            greaterThanOrEqualTo(4.5),
            reason: '$b $block',
          );
        }
      }
      expect(
        _contrast(HxBlocks.heroInk, blocks.hero),
        greaterThanOrEqualTo(4.5),
      );
    }
  });

  test('cards are outlined and have no drawings', () {
    final look = HxLook.of(HxDesign.ink);
    expect(look.outlinedCards, isTrue);
    expect(look.useGlass, isFalse);
    expect(look.showsDoodles, isFalse);
    expect(look.fontBody, 'PlusJakartaSans');
    for (final b in Brightness.values) {
      final theme = AppTheme.buildTheme(
        b,
        AppColorTheme.classicBlue,
        HxDesign.ink,
      );
      final shape = theme.cardTheme.shape! as RoundedRectangleBorder;
      expect(shape.side.color, _ink(b).outlineVariant);
    }
  });

  test('the watch offers Ink, with white text readable on its rows', () {
    expect(watchColourChoices.map((c) => c.id), contains('ink'));
    final deep = Color(0xFF000000 | watchPalettes()['ink']!['deep']!);
    expect(_contrast(Colors.white, deep), greaterThanOrEqualTo(4.5));
  });
}
