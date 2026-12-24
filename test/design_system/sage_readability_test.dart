import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/coach/domain/coach_item.dart';
import 'package:herculex/features/coach/presentation/widgets/coach_action_button.dart';
import 'package:herculex/features/dashboard/application/dashboard_providers.dart';
import 'package:herculex/features/dashboard/presentation/dashboard_widgets.dart';
import 'package:herculex/features/health/application/cycle_providers.dart';
import 'package:herculex/features/health/domain/cycle_adjuster.dart';
import 'package:herculex/features/nutrition/domain/daily_totals.dart';
import 'package:herculex/features/nutrition/domain/macro_targets.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/features/workouts/data/micro_workouts_repository.dart';
import 'package:herculex/features/workouts/presentation/sheets/duration_wheel_sheet.dart';

import '../support/card_harness.dart';

class _NoRepo extends Fake implements MicroWorkoutsRepository {}

final _doneMinis = <Override>[
  microWorkoutsRepositoryProvider.overrideWith((ref) => _NoRepo()),
  microWorkoutsTodayProvider.overrideWith(
    (ref) => Stream.value([
      MicroWorkoutStatus(
        MicroWorkoutData(
          id: 1,
          name: '20 Push-ups',
          exerciseId: 1,
          targetReps: 20,
          timesPerDay: 3,
          active: true,
          createdAt: DateTime(2026, 12),
        ),
        3,
      ),
    ]),
  ),
];

final _cycle = <Override>[
  cycleAdjustmentProvider.overrideWith(
    (ref) async => const CycleAdjustmentResult(
      phase: CyclePhase.follicular,
      volumeFactor: 1,
      statusLabel: 'Normal volume',
      trainingRecommendation: 'Train as planned.',
      nutritionRecommendation: '',
      dayOfCycle: 11,
      totalCycleDays: 28,
      daysUntilNextPeriod: 16,
    ),
  ),
];

void _expectWhole(WidgetTester t, String text) {
  final p = t.renderObject<RenderParagraph>(find.text(text));
  expect(p.didExceedMaxLines, isFalse, reason: '"$text" is cut off');
}

void main() {
  for (final b in Brightness.values) {
    final blocks = b == Brightness.dark ? HxBlocks.night : HxBlocks.day;
    final hx = paletteOf(HxDesign.sage, b);

    testWidgets('the carbs bar shows on the food tile, $b', (t) async {
      await pumpCard(
        t,
        const LiveMacrosGrid(
          totals: DailyTotals(kcal: 1200, proteinG: 80, carbsG: 100, fatG: 40),
          targets: MacroTargets(
            kcal: 2200,
            proteinG: 160,
            carbsG: 220,
            fatG: 70,
          ),
        ),
        brightness: b,
        width: 312,
      );
      final carbs = t
          .widgetList<HxStatTile>(find.byType(HxStatTile))
          .singleWhere((x) => x.label == 'CARBS');

      expect(contrastOf(carbs.accent, blocks.food), greaterThanOrEqualTo(3));
    });

    testWidgets('finished mini workouts read on their tile, $b', (t) async {
      await pumpCard(
        t,
        const MiniWorkoutsCard(),
        overrides: _doneMinis,
        brightness: b,
        width: 312,
      );

      expect(
        dimTexts(t, find.byType(MiniWorkoutsCard), blocks.training),
        isEmpty,
      );
    });

    testWidgets('the mini workouts title is whole, $b', (t) async {
      await pumpCard(
        t,
        const MiniWorkoutsCard(),
        overrides: _doneMinis,
        brightness: b,
        width: 312,
        textScale: 1.15,
      );

      _expectWhole(t, 'Mini Workouts');
    });

    testWidgets('the chosen duration preset reads, $b', (t) async {
      await pumpCard(
        t,
        const DurationWheelSheet(initialSeconds: 30),
        brightness: b,
        width: 390,
        height: 844,
      );
      final chosen = t
          .widgetList<ChoiceChip>(find.byType(ChoiceChip))
          .singleWhere((c) => c.selected);

      expect(chosen.labelStyle!.color, hx.onSurface);
    });

    test('a switch that is on has a thumb in the on-accent ink, $b', () {
      Color? thumb(HxDesign design) => AppTheme.buildTheme(
        b,
        AppColorTheme.classicBlue,
        design,
      ).switchTheme.thumbColor!.resolve({WidgetState.selected});

      expect(thumb(HxDesign.sage), hx.onPrimary);
      expect(thumb(HxDesign.standard), Colors.white);
    });

    testWidgets('the coach button stands out from its tile, $b', (t) async {
      await pumpCard(
        t,
        const CoachActionButton(action: CoachOpenRoute('Open food', '/food')),
        brightness: b,
      );
      final fill = t
          .widget<Material>(
            find
                .descendant(
                  of: find.byType(FilledButton),
                  matching: find.byType(Material),
                )
                .first,
          )
          .color!;

      for (final tile in [
        blocks.food,
        blocks.training,
        blocks.sleep,
        blocks.sand,
      ]) {
        expect(contrastOf(fill, tile), greaterThanOrEqualTo(3));
      }
    });

    for (final scale in [1.15, 1.3]) {
      testWidgets('the cycle card fits half a row at $scale, $b', (t) async {
        await pumpCard(
          t,
          const CycleFocusCard(),
          overrides: _cycle,
          brightness: b,
          width: halfCardWidth,
          textScale: scale,
        );

        expect(t.takeException(), isNull);
      });
    }

    testWidgets('the calendar title is whole, $b', (t) async {
      await pumpCard(
        t,
        const WorkoutCalendarCard(),
        brightness: b,
        width: 342,
        overrides: [
          weekCalendarSummaryProvider.overrideWith(
            (ref, date) => const AsyncLoading(),
          ),
        ],
      );

      _expectWhole(t, 'Workout Calendar');
    });
  }
}
