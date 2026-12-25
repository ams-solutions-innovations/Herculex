import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

Future<BuildContext> _contextFor(
  WidgetTester tester,
  Brightness brightness, {
  AppColorTheme theme = AppColorTheme.classicBlue,
  HxDesign design = HxDesign.standard,
}) async {
  late BuildContext captured;
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.buildTheme(brightness, theme, design),
      themeAnimationDuration: Duration.zero,
      home: Builder(
        builder: (context) {
          captured = context;
          return const SizedBox.shrink();
        },
      ),
    ),
  );
  return captured;
}

void main() {
  testWidgets('standard returns the literal in every theme and brightness', (
    tester,
  ) async {
    for (final theme in AppColorTheme.values) {
      for (final brightness in Brightness.values) {
        final context = await _contextFor(tester, brightness, theme: theme);
        expect(
          context.hxSwap(Colors.white, (hx) => hx.onPrimary),
          Colors.white,
        );
        expect(context.hxInk(const Color(0xFFAED581)), const Color(0xFFAED581));
      }
    }
  });

  testWidgets('training orange is ink as text in day sage only', (t) async {
    final day = await _contextFor(t, Brightness.light, design: HxDesign.sage);
    expect(day.hxTextOn(day.hx.domainTraining), day.hx.onSurface);
    final night = await _contextFor(t, Brightness.dark, design: HxDesign.sage);
    expect(night.hxTextOn(night.hx.domainTraining), night.hx.domainTraining);
    final std = await _contextFor(t, Brightness.light);
    expect(std.hxTextOn(std.hx.domainTraining), std.hx.domainTraining);
  });

  testWidgets('sage takes the palette colour', (tester) async {
    final day = await _contextFor(
      tester,
      Brightness.light,
      design: HxDesign.sage,
    );
    expect(
      day.hxSwap(Colors.redAccent, (hx) => hx.danger),
      const Color(0xFFB3261E),
    );
    final night = await _contextFor(
      tester,
      Brightness.dark,
      design: HxDesign.sage,
    );
    expect(
      night.hxSwap(Colors.redAccent, (hx) => hx.danger),
      const Color(0xFFFF9A8A),
    );
  });

  test('inked category colours read on a sage card', () {
    const categories = [
      0xFFAED581,
      0xFFFFD54F,
      0xFF4DD0E1,
      0xFFFFB74D,
      0xFF81C784,
      0xFFEAB308,
      0xFF84CC16,
      0xFF94A3B8,
      0xFF42A5F5,
      0xFFE53935,
    ];
    for (final brightness in Brightness.values) {
      final sage = HxColors.of(
        brightness,
        AppColorTheme.classicBlue,
        HxDesign.sage,
      );
      for (final value in categories) {
        expect(
          _contrast(inkedOnPaper(Color(value), sage), sage.surfaceContainer),
          greaterThanOrEqualTo(4.5),
          reason: '${value.toRadixString(16)} on $brightness',
        );
      }
    }
  });

  test('inked colour reads on its own tinted pill', () {
    double contrast(Color a, Color b) {
      final la = a.computeLuminance(), lb = b.computeLuminance();
      return ((la > lb ? la : lb) + 0.05) / ((la > lb ? lb : la) + 0.05);
    }

    for (final brightness in Brightness.values) {
      final hx = AppTheme.buildTheme(
        brightness,
        AppColorTheme.classicBlue,
        HxDesign.sage,
      ).extension<HxColors>()!;
      for (final raw in [
        hx.macroProtein,
        hx.macroCarbs,
        hx.macroFat,
        hx.macroKcal,
      ]) {
        final pill = Color.alphaBlend(
          raw.withValues(alpha: 0.15),
          hx.surfaceContainer,
        );
        expect(
          contrast(inkedOnPaper(raw, hx, tint: 0.15), pill),
          greaterThanOrEqualTo(4.5),
          reason: '$brightness $raw',
        );
      }
    }
  });

  test('ink can be measured on a tile instead of a card', () {
    final hx = HxColors.of(
      Brightness.light,
      AppColorTheme.classicBlue,
      HxDesign.sage,
    );
    final tile = HxBlocks.day.sand;
    const data = Color(0xFFC2410C); // reads on white, just misses on sand
    double contrast(Color a, Color b) =>
        (b.computeLuminance() + 0.05) / (a.computeLuminance() + 0.05);
    final onCard = inkedOnPaper(data, hx);
    final onTile = inkedOnPaper(data, hx, on: tile);
    expect(contrast(onTile, tile), greaterThanOrEqualTo(4.5));
    expect(onTile.computeLuminance(), lessThan(onCard.computeLuminance()));
  });
}
