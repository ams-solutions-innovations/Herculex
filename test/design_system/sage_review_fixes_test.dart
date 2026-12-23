import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/components/premium_button.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/workouts/presentation/widgets/equipment_icon.dart';
import 'package:herculex/features/workouts/presentation/widgets/exercise_artwork.dart';

/// Contrast failures the S4 review found on screens the literal scan passed.
void main() {
  double contrast(Color a, Color b) {
    final la = a.computeLuminance(), lb = b.computeLuminance();
    return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
  }

  Future<BuildContext> pump(
    WidgetTester tester,
    Brightness brightness,
    HxDesign design,
    Widget Function(BuildContext) child,
  ) async {
    late BuildContext captured;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.buildTheme(
          brightness,
          AppColorTheme.classicBlue,
          design,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) {
              captured = context;
              return Center(child: child(context));
            },
          ),
        ),
      ),
    );
    // The theme animates from the previous pump's theme.
    await tester.pumpAndSettle();
    return captured;
  }

  testWidgets('primary button text reads on its fill', (tester) async {
    for (final brightness in Brightness.values) {
      final context = await pump(
        tester,
        brightness,
        HxDesign.sage,
        (_) => PremiumButton(text: 'Save', onTap: () {}),
      );
      final text = tester.widget<Text>(find.text('Save'));
      expect(text.style!.color, context.hx.onPrimary, reason: '$brightness');
    }
    await pump(
      tester,
      Brightness.dark,
      HxDesign.standard,
      (_) => PremiumButton(text: 'Save', onTap: () {}),
    );
    expect(tester.widget<Text>(find.text('Save')).style!.color, Colors.white);
  });

  Color glyph(WidgetTester tester) =>
      tester.widget<EquipmentGlyph>(find.byType(EquipmentGlyph)).color;

  testWidgets('exercise placeholder glyph reads on either picker fill', (
    tester,
  ) async {
    Widget art(Color fill) =>
        ExerciseArtwork.fromSlug(slug: 'no-such-art', fallbackColor: fill);
    for (final brightness in Brightness.values) {
      var context = await pump(
        tester,
        brightness,
        HxDesign.sage,
        (c) => art(c.hx.primaryContainer.withValues(alpha: 0.35)),
      );
      final behind = Color.alphaBlend(
        context.hx.primaryContainer.withValues(alpha: 0.35),
        context.hx.surfaceContainer,
      );
      expect(contrast(glyph(tester), behind), greaterThanOrEqualTo(3.0));

      context = await pump(
        tester,
        brightness,
        HxDesign.sage,
        (c) => art(c.hx.primary),
      );
      expect(glyph(tester), context.hx.onPrimary);
    }
    await pump(
      tester,
      Brightness.light,
      HxDesign.standard,
      (c) => art(c.hx.primaryContainer.withValues(alpha: 0.35)),
    );
    expect(glyph(tester), Colors.white);
  });

  const nutrition = 'lib/features/nutrition/presentation';

  // Palette accents are not literals, so the literal guard cannot see them.
  test('accent colours are not used raw as text or icons', () {
    final raw = RegExp(
      r'^\s*color: (color|AppColors\.macro\w+|hx\.domainTraining)[,)]+$',
    );
    final found = <String>[];
    for (final path in [
      '$nutrition/dialogs/rambler_food_dialog.dart',
      '$nutrition/widgets/rambler_recipe_item_card.dart',
      '$nutrition/widgets/rambler_recipe_summary_card.dart',
      '$nutrition/views/nutrition_view.dart',
      '$nutrition/views/nutrition_targets_view.dart',
      '$nutrition/views/recipe_builder_view.dart',
      '$nutrition/sheets/log_entry_sheet.dart',
      'lib/features/profile/presentation/profile_view/_target_cards.part.dart',
      'lib/features/profile/presentation/profile_view/_fun_fact.part.dart',
      'lib/features/workouts/presentation/views/micro_workouts_view.dart',
    ]) {
      final lines = File(path).readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (!raw.hasMatch(lines[i])) continue;
        // Text and icon colours only: dots, bars and borders keep the accent.
        final opener = lines
            .sublist(math.max(0, i - 6), i)
            .reversed
            .firstWhere(
              (l) => RegExp(r'\b[\w.]+\($').hasMatch(l.trimRight()),
              orElse: () => '',
            );
        if (RegExp(r'(TextStyle|copyWith|Icon)\($').hasMatch(opener.trim())) {
          found.add('$path:${i + 1}');
        }
      }
    }
    expect(found, isEmpty);
  });

  test('glyphs on an accent fill take onPrimary', () {
    String read(String path) => File(path).readAsStringSync();
    const workouts = 'lib/features/workouts/presentation';
    const dream = 'lib/features/profile/presentation/dream_physique_view';

    final scan = read('$workouts/dialogs/exercise_ai_scan_dialog.dart');
    final badge = scan.substring(
      scan.indexOf(
        'color: AppColors.primary,\n'
        '                      borderRadius: BorderRadius.circular(8),',
      ),
      scan.indexOf('res.identifiedName'),
    );
    expect('hx.onPrimary'.allMatches(badge).length, 2, reason: 'AI badge');

    final tag = read('$dream/_parts.part.dart');
    expect(
      tag.substring(tag.indexOf('class _DpPhotoTag')),
      contains('hx.onPrimary'),
      reason: 'GOAL tag',
    );

    final history = read(
      '$workouts/widgets/exercise_history_session_card.dart',
    );
    expect(
      'hx.macroFatText'.allMatches(history).length,
      greaterThanOrEqualTo(2),
      reason: 'PR badges',
    );
  });
}
