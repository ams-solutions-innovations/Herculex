import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

Future<Map<HxBlock, Color?>> _blocks(
  WidgetTester t,
  Brightness brightness,
  HxDesign design,
) async {
  late Map<HxBlock, Color?> found;
  await t.pumpWidget(
    MaterialApp(
      theme: AppTheme.buildTheme(brightness, AppColorTheme.classicBlue, design),
      themeAnimationDuration: Duration.zero,
      home: Builder(
        builder: (context) {
          found = {for (final b in HxBlock.values) b: context.hxBlock(b)};
          return const SizedBox.shrink();
        },
      ),
    ),
  );
  return found;
}

void main() {
  test('ink and captions read on every tile (4.5:1)', () {
    for (final (b, blocks) in [
      (Brightness.light, HxBlocks.day),
      (Brightness.dark, HxBlocks.night),
    ]) {
      final hx = HxColors.of(b, AppColorTheme.classicBlue, HxDesign.sage);
      for (final block in HxBlock.values.where((v) => v != HxBlock.hero)) {
        for (final fg in [hx.onSurface, hx.onSurfaceVariant, hx.secondary]) {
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

  testWidgets('standard has no tint', (t) async {
    for (final b in Brightness.values) {
      final found = await _blocks(t, b, HxDesign.standard);
      expect(found.values, everyElement(isNull), reason: '$b');
    }
  });

  testWidgets('sage picks day or night', (t) async {
    final day = await _blocks(t, Brightness.light, HxDesign.sage);
    final night = await _blocks(t, Brightness.dark, HxDesign.sage);
    for (final block in HxBlock.values) {
      expect(day[block], HxBlocks.day.fill(block), reason: '$block');
      expect(night[block], HxBlocks.night.fill(block), reason: '$block');
    }
    expect(day[HxBlock.sleep], const Color(0xFFDCD1FF));
    expect(night[HxBlock.sleep], const Color(0xFF33246E));
    expect(night[HxBlock.hero], const Color(0xFFFFD84D));
  });

  testWidgets('track and plate: sage only', (t) async {
    for (final b in Brightness.values) {
      for (final design in HxDesign.values) {
        late Color? track, plate;
        await t.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            theme: AppTheme.buildTheme(b, AppColorTheme.classicBlue, design),
            themeAnimationDuration: Duration.zero,
            home: Builder(
              builder: (context) {
                track = context.hxTrack;
                plate = context.hxPlate;
                return const SizedBox.shrink();
              },
            ),
          ),
        );
        if (design == HxDesign.standard) {
          expect((track, plate), (null, null), reason: '$b');
        } else {
          final ink = HxColors.of(
            b,
            AppColorTheme.classicBlue,
            design,
          ).onSurface;
          expect(track, ink.withValues(alpha: 0.12), reason: '$b');
          expect(
            plate,
            b == Brightness.dark
                ? const Color(0xFF140F2E)
                : const Color(0xFFFFFFFF),
          );
        }
      }
    }
  });
}
