import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/analytics/application/analytics_providers.dart';
import 'package:herculex/features/analytics/application/daily_brief_providers.dart';
import 'package:herculex/features/analytics/application/insight_notes_providers.dart';
import 'package:herculex/features/analytics/domain/daily_brief/daily_brief_composer.dart';
import 'package:herculex/features/analytics/domain/insights_week_summary.dart';
import 'package:herculex/features/analytics/presentation/views/insights_trends_view.dart';
import 'package:herculex/features/coach/application/coach_providers.dart';
import 'package:herculex/features/coach/domain/coach_day.dart';
import 'package:herculex/features/coach/domain/coach_item.dart';
import 'package:herculex/features/coach/presentation/widgets/coach_line_card.dart';
import 'package:herculex/features/dashboard/application/dashboard_providers.dart';
import 'package:herculex/features/dashboard/presentation/dashboard_widgets.dart';
import 'package:herculex/features/health/application/cycle_providers.dart';
import 'package:herculex/features/health/domain/cycle_adjuster.dart';
import 'package:herculex/features/nutrition/domain/daily_totals.dart';
import 'package:herculex/features/nutrition/domain/macro_targets.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/features/workouts/data/micro_workouts_repository.dart';
import 'package:herculex/features/workouts/presentation/sheets/duration_wheel_sheet.dart';

import 'package:shared_preferences/shared_preferences.dart';

import '../features/analytics/daily_brief/brief_fixtures.dart';
import '../support/card_harness.dart';
import '../support/fake_clock.dart';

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

/// The longest advice the app gives.
const _lutealAdvice =
    'Progesterone rises, increasing body temperature and metabolic demand. '
    'Emphasize steady-state cardio, moderate resistance, and active recovery.';

List<Override> _luteal({required bool manual}) => [
  cycleAdjustmentProvider.overrideWith(
    (ref) async => CycleAdjustmentResult(
      phase: CyclePhase.luteal,
      volumeFactor: 0.85,
      statusLabel: manual
          ? 'MANUAL OVERRIDE (VOLUME -15%)'
          : 'VOLUME REDUCED 15%',
      trainingRecommendation: _lutealAdvice,
      nutritionRecommendation: '',
      dayOfCycle: 20,
      totalCycleDays: 28,
      daysUntilNextPeriod: 8,
      isManualOverride: manual,
    ),
  ),
];

/// A box that shrinks the cycle card to fit its slot.
Finder _shrinker() => find.ancestor(
  of: find.text(_lutealAdvice),
  matching: find.byType(FittedBox),
);

void _expectWhole(WidgetTester t, String text) {
  final p = t.renderObject<RenderParagraph>(find.text(text));
  expect(p.didExceedMaxLines, isFalse, reason: '"$text" is cut off');
}

/// The Trends screen with a day of brief data and every chart still loading.
Future<void> _pumpTrends(
  WidgetTester t, {
  required HxDesign design,
  Brightness brightness = Brightness.light,
  Size size = const Size(390, 6000),
  InsightsWeekSummary? week,
}) async {
  final (oldBrightness, oldDesign) = (AppColors.brightness, AppColors.design);
  AppColors.brightness = brightness;
  AppColors.design = design;
  addTearDown(() {
    AppColors.brightness = oldBrightness;
    AppColors.design = oldDesign;
  });
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final inputs = fullDay();
  Future<T> never<T>() => Completer<T>().future;

  await t.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        clockProvider.overrideWithValue(FakeClock(now)),
        sharedPreferencesProvider.overrideWithValue(prefs),
        dailyBriefInputsProvider.overrideWith((ref) async => inputs),
        dailyBriefProvider.overrideWith(
          (ref) async => composeDailyBrief(inputs),
        ),
        insightNotesProvider.overrideWith((ref) => never()),
        insightsWeekSummaryProvider.overrideWith(
          (ref) => week == null ? never() : Future.value(week),
        ),
        recoveryV3Provider.overrideWith((ref) => never()),
        recoveryWarningsProvider.overrideWith((ref) => never()),
        cnsTrendsProvider.overrideWith((ref) => never()),
        topOneRmsProvider.overrideWith((ref) => never()),
        weeklyTonnageProvider.overrideWith((ref) => never()),
        pushPullBalanceProvider.overrideWith((ref) => never()),
        sleepVsRpeProvider.overrideWith((ref) => never()),
        hrVsTonnageProvider.overrideWith((ref) => never()),
      ],
      child: MaterialApp(
        theme: AppTheme.buildTheme(
          brightness,
          AppColorTheme.classicBlue,
          design,
        ),
        themeAnimationDuration: Duration.zero,
        home: const InsightsTrendsView(),
      ),
    ),
  );
  for (var i = 0; i < 10; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

const _week = InsightsWeekSummary(
  sessions: 3,
  tonnageKg: 1000,
  lastWeekTonnageKg: 900,
  readiness: 0.8,
  leastRecoveredMuscle: null,
  leastRecoveredScore: null,
  advice: 'Train as planned.',
);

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

    for (final domain in CoachDomain.values) {
      testWidgets('the ${domain.name} coach button stands out, $b', (t) async {
        final tile = switch (domain) {
          CoachDomain.sleep => blocks.sleep,
          CoachDomain.food => blocks.food,
          CoachDomain.training => blocks.training,
          CoachDomain.body => blocks.body,
          CoachDomain.labs => blocks.sand,
        };
        await pumpCard(
          t,
          const CoachLineCard(),
          brightness: b,
          overrides: [
            coachDayProvider.overrideWith(
              (ref) async => CoachDay(
                subject: CoachItem(
                  id: domain.name,
                  domain: domain,
                  kind: CoachKind.tip,
                  priority: 80,
                  certainty: CoachCertainty.measured,
                  headline: 'Go to bed early',
                  body: 'You slept 6h.',
                  cooldownKey: domain.name,
                  action: const CoachOpenRoute('Open food', '/food'),
                ),
              ),
            ),
            coachShownRecorderProvider.overrideWithValue((_) async {}),
          ],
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

        expect(contrastOf(fill, tile), greaterThanOrEqualTo(3));
      });
    }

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

    testWidgets('the cycle card fits its stack, $b', (t) async {
      for (final manual in [false, true]) {
        for (final width in [260.0, 300.0, 312.0, 330.0, 345.0]) {
          for (final scale in [1.0, 1.15, 1.3, 2.0]) {
            await pumpCard(
              t,
              const CycleFocusCard(),
              overrides: _luteal(manual: manual),
              brightness: b,
              width: width,
              // A stack of cards has a fixed height.
              height: 184,
              textScale: scale,
            );
            final at = '$width px at $scale, manual $manual';

            expect(t.takeException(), isNull, reason: at);
            expect(
              t.widget<Text>(find.text(_lutealAdvice)).maxLines,
              scale > 1.15 ? 1 : 2,
              reason: at,
            );
          }
        }
      }
    });

    testWidgets('the cycle advice stays legible at the largest text, $b', (
      t,
    ) async {
      await pumpCard(
        t,
        const CycleFocusCard(),
        overrides: _luteal(manual: true),
        brightness: b,
        width: 345,
        height: 184,
        textScale: 3,
      );
      final advice = find.text(_lutealAdvice);
      final shrink =
          (t.getTopRight(advice) - t.getTopLeft(advice)).dx /
          t.getSize(advice).width;
      final drawn =
          MediaQuery.textScalerOf(
            t.element(advice),
          ).scale(t.widget<Text>(advice).style!.fontSize!) *
          shrink;

      expect(t.takeException(), isNull);
      // No smaller than the advice at ordinary text size.
      expect(drawn, greaterThanOrEqualTo(15));
    });

    testWidgets('the cycle card outside a stack keeps two lines, $b', (
      t,
    ) async {
      await pumpCard(
        t,
        const CycleFocusCard(),
        overrides: _luteal(manual: false),
        brightness: b,
        width: 345,
        textScale: 1.3,
      );

      expect(t.takeException(), isNull);
      expect(t.widget<Text>(find.text(_lutealAdvice)).maxLines, 2);
      expect(_shrinker(), findsNothing);
    });

    testWidgets('the standard cycle card is as it was, $b', (t) async {
      await pumpCard(
        t,
        const CycleFocusCard(),
        design: HxDesign.standard,
        overrides: _luteal(manual: false),
        brightness: b,
        width: 345,
        height: 184,
      );
      t.takeException();

      expect(t.widget<Text>(find.text(_lutealAdvice)).maxLines, 2);
      expect(_shrinker(), findsNothing);
    });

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

  for (final b in Brightness.values) {
    final hx = paletteOf(HxDesign.sage, b);

    testWidgets('the Trends headings read, $b', (t) async {
      await _pumpTrends(t, design: HxDesign.sage, brightness: b);

      for (final heading in ['TRAINING', 'BODY']) {
        final color = t.widget<Text>(find.text(heading)).style!.color!;
        expect(
          contrastOf(color, hx.background),
          greaterThanOrEqualTo(4.5),
          reason: heading,
        );
      }
    });

    testWidgets('the Trends week chip reads on a wide screen, $b', (t) async {
      await _pumpTrends(
        t,
        design: HxDesign.sage,
        brightness: b,
        size: const Size(900, 6000),
        week: _week,
      );

      // The chip's wash over the hero card's wash.
      final card = Color.alphaBlend(
        hx.domainTraining.withValues(alpha: hx.isDark ? 0.16 : 0.12),
        hx.surfaceContainerLowest,
      );
      final chip = Color.alphaBlend(
        hx.domainTraining.withValues(alpha: 0.15),
        card,
      );
      final color = t.widget<Text>(find.text('THIS WEEK')).style!.color!;
      expect(contrastOf(color, chip), greaterThanOrEqualTo(4.5));
    });
  }

  for (final design in [HxDesign.sage, HxDesign.standard]) {
    testWidgets('"See the numbers" cards have the card corners, $design', (
      t,
    ) async {
      await _pumpTrends(t, design: design);

      final want = design == HxDesign.sage
          ? HxLook.of(HxDesign.sage).cardRadius
          : 20.0;
      for (final title in [
        'Estimated 1RM',
        'Weekly tonnage',
        'Push / Pull Volume',
      ]) {
        final container = t
            .widgetList<Container>(
              find.ancestor(
                of: find.text(title),
                matching: find.byType(Container),
              ),
            )
            .firstWhere(
              (c) =>
                  c.decoration is BoxDecoration &&
                  (c.decoration! as BoxDecoration).borderRadius != null,
            );
        expect(
          (container.decoration! as BoxDecoration).borderRadius,
          BorderRadius.circular(want),
          reason: title,
        );
      }
    });
  }
}
