import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/watch/application/watch_palettes.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

HxColors _frost(Brightness b) =>
    HxColors.of(b, AppColorTheme.pinky, HxDesign.frost);

/// The bare ground, top to bottom. Anything can scroll over any of it.
List<Color> _ground(HxColors p) => [
  p.gradientTop,
  p.gradientMid,
  p.gradientBottom,
  p.background,
];

/// A glass card laid on each part of the ground, and the opaque surfaces.
List<Color> _cards(HxColors p) => [
  for (final g in _ground(p)) Color.alphaBlend(p.glassFill, g),
  p.surfaceContainer,
  p.surfaceContainerLowest,
];

void main() {
  test('frost ignores the colour theme', () {
    for (final b in Brightness.values) {
      expect(
        identical(
          _frost(b),
          HxColors.of(b, AppColorTheme.oceanTeal, HxDesign.frost),
        ),
        isTrue,
      );
    }
  });

  test('the ground runs teal and the glass lets it through', () {
    for (final b in Brightness.values) {
      final p = _frost(b);
      expect(p.gradientTop, isNot(p.gradientBottom), reason: '$b');
      expect(p.glassFill.a, lessThan(1), reason: '$b');
      // Sheets and dialogs cover what is behind them: never glass on glass.
      expect(p.surfaceContainer.a, 1, reason: '$b');
      expect(p.surfaceContainerLowest.a, 1, reason: '$b');
    }
  });

  test('text reaches 4.5:1 on the ground and on glass over it', () {
    for (final b in Brightness.values) {
      final p = _frost(b);
      for (final fg in [
        p.onSurface,
        p.onSurfaceVariant,
        p.secondary,
        p.tertiary,
        p.primaryText,
      ]) {
        for (final bg in [..._ground(p), ..._cards(p)]) {
          expect(
            _contrast(fg, bg),
            greaterThanOrEqualTo(4.5),
            reason: '$b $fg on $bg',
          );
        }
      }
    }
  });

  test('coloured words reach 4.5:1 on a card', () {
    for (final b in Brightness.values) {
      final p = _frost(b);
      for (final fg in [p.macroFatText, p.danger, p.success, p.warning]) {
        for (final bg in _cards(p)) {
          expect(
            _contrast(fg, bg),
            greaterThanOrEqualTo(4.5),
            reason: '$b $fg on $bg',
          );
        }
      }
    }
  });

  test('onPrimary reads on every accent fill', () {
    for (final b in Brightness.values) {
      final p = _frost(b);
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

  test('ink and captions read on every tile over the ground', () {
    for (final b in Brightness.values) {
      final p = _frost(b);
      final blocks = HxBlocks.of(HxDesign.frost, b);
      for (final block in HxBlock.values.where((v) => v != HxBlock.hero)) {
        for (final g in _ground(p)) {
          final tile = Color.alphaBlend(blocks.fill(block), g);
          for (final fg in [p.onSurface, p.onSurfaceVariant, p.secondary]) {
            expect(
              _contrast(fg, tile),
              greaterThanOrEqualTo(4.5),
              reason: '$b $block over $g',
            );
          }
        }
      }
      expect(
        _contrast(blocks.heroText, blocks.hero),
        greaterThanOrEqualTo(4.5),
      );
      // The hero button: white on the hero's own ink.
      expect(
        _contrast(Colors.white, blocks.heroText),
        greaterThanOrEqualTo(4.5),
      );
    }
  });

  test('no drawings, no live blur, Figtree', () {
    final look = HxLook.of(HxDesign.frost);
    expect(look.frostedCards, isTrue);
    expect(look.useGlass, isFalse);
    expect(look.showsDoodles, isFalse);
    expect(look.fontBody, 'Figtree');
    for (final b in Brightness.values) {
      final theme = AppTheme.buildTheme(
        b,
        AppColorTheme.classicBlue,
        HxDesign.frost,
      );
      expect(theme.cardTheme.color, _frost(b).glassFill);
      final shape = theme.cardTheme.shape! as RoundedRectangleBorder;
      expect(shape.side.color, _frost(b).glassBorder);
      // A solid bar would be a band across the ground.
      expect(theme.appBarTheme.backgroundColor, Colors.transparent);
    }
  });

  testWidgets('cards are glass and nothing blurs', (tester) async {
    for (final b in Brightness.values) {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.buildTheme(
            b,
            AppColorTheme.classicBlue,
            HxDesign.frost,
          ),
          themeAnimationDuration: Duration.zero,
          home: Builder(
            builder: (context) => Column(
              children: [
                const HxCard(child: Text('card')),
                HxGlass(
                  fill: context.hxBlock(HxBlock.food),
                  child: const Text('tile'),
                ),
              ],
            ),
          ),
        ),
      );

      final card = tester.widget<Container>(
        find
            .ancestor(of: find.text('card'), matching: find.byType(Container))
            .first,
      );
      expect((card.decoration! as BoxDecoration).color, _frost(b).glassFill);

      final tile = tester.widget<DecoratedBox>(
        find
            .ancestor(
              of: find.text('tile'),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      final decoration = tile.decoration as BoxDecoration;
      expect(decoration.color, HxBlocks.of(HxDesign.frost, b).food);
      // A shadow would show through the glass as a smudge.
      expect(decoration.boxShadow, isNull);
      expect(find.byType(BackdropFilter), findsNothing);
    }
  });

  test('the watch offers Frost, with white text readable on its rows', () {
    expect(watchColourChoices.map((c) => c.id), contains('frost'));
    final deep = Color(0xFF000000 | watchPalettes()['frost']!['deep']!);
    expect(_contrast(Colors.white, deep), greaterThanOrEqualTo(4.5));
  });
}
