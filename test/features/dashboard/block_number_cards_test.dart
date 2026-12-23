import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/analytics/application/analytics_providers.dart';
import 'package:herculex/features/analytics/domain/weekly_muscle_volume.dart';
import 'package:herculex/features/dashboard/application/dashboard_providers.dart';
import 'package:herculex/features/dashboard/domain/streaks.dart';
import 'package:herculex/features/dashboard/presentation/dashboard_widgets.dart';
import 'package:herculex/features/dashboard/presentation/widgets/block_figure.dart';
import 'package:herculex/features/sleep/application/sleep_intelligence_providers.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';
import 'package:herculex/features/steps/application/steps_providers.dart';
import 'package:herculex/features/steps/domain/step_record.dart';

import '../../support/card_harness.dart';
import '../../support/home_fixtures.dart' show cns86;

List<Override> _sleep(double? hours) => [
  todaySleepProvider.overrideWith(
    (ref) => Stream.value(
      hours == null
          ? null
          : SleepRecord(dateIso: '2026-12-19', totalHours: hours),
    ),
  ),
  todaySleepScoreProvider.overrideWith((ref) => null),
  sleepIntelligenceProvider.overrideWith(
    (ref, night) async => throw StateError('none'),
  ),
];

List<Override> _steps(int? count) => [
  todayStepsProvider.overrideWith(
    (ref) => Stream.value(
      count == null
          ? null
          : StepRecord(
              dateIso: '2026-12-19',
              stepCount: count,
              goal: 9000,
              distanceKm: 4,
              activeKcal: 200,
              activeMinutes: 40,
            ),
    ),
  ),
  stepGoalProvider.overrideWith((ref) => 9000),
];

final _volume = [
  weeklyMuscleVolumeProvider.overrideWith(
    (ref) async => WeeklyMuscleVolume(
      weekStart: DateTime(2026, 12, 14),
      totalTonnageKg: 1000,
      totalSets: 42,
      byMuscle: const [],
    ),
  ),
];

final _cns = [cnsTrendsProvider.overrideWith((ref) async => cns86)];

List<Override> _streaks(Streak s) => [
  nutritionStreakProvider.overrideWith((ref) => s),
  workoutStreakProvider.overrideWith((ref) => s),
];

const _streak = Streak(current: 4, best: 12, activeToday: true);

/// (card, overrides, label, value, hint, block)
final _cards = <(Widget, List<Override>, String, String, String, HxBlock)>[
  (
    const SleepDashboardCard(),
    _sleep(7.5),
    'SLEEP',
    '7.5 h',
    'Goal 8 h',
    HxBlock.sleep,
  ),
  (
    const StepsDashboardCard(),
    _steps(6420),
    'STEPS TODAY',
    '6,420',
    'of 9,000 steps',
    HxBlock.body,
  ),
  (
    const WeeklyVolumeMiniCard(),
    _volume,
    'TOTAL VOLUME',
    '42 sets',
    'this week',
    HxBlock.training,
  ),
  (
    const CnsLoadMiniCard(),
    _cns,
    'CNS LOAD',
    '${(cns86.readiness * 100).round()}%',
    cns86.status,
    HxBlock.sleep,
  ),
  (
    const NutritionStreakCard(),
    _streaks(_streak),
    'NUTRITION STREAK',
    '4 days',
    'Best 12 days',
    HxBlock.food,
  ),
  (
    const WorkoutStreakCard(),
    _streaks(_streak),
    'WORKOUT STREAK',
    '4 weeks',
    'Best 12 weeks',
    HxBlock.training,
  ),
];

Finder _figure = find.byType(BlockFigure);

void main() {
  for (final (card, overrides, label, value, hint, block) in _cards) {
    final name = card.runtimeType;
    final surface = switch (card) {
      SleepDashboardCard() || StepsDashboardCard() => HxCard,
      _ => DashboardPill,
    };

    testWidgets('$name is a tinted number in sage', (t) async {
      for (final width in [halfCardWidth, 312.0]) {
        await pumpCard(t, card, overrides: overrides, width: width);
        final f = t.widget<BlockFigure>(_figure);
        expect((f.label, f.value, f.hint), (label, value, hint));
        expect(
          wears(t, find.byType(surface), HxBlocks.day.fill(block)),
          isTrue,
        );
      }
      await pumpCard(
        t,
        card,
        overrides: overrides,
        brightness: Brightness.dark,
      );
      expect(
        wears(t, find.byType(surface), HxBlocks.night.fill(block)),
        isTrue,
      );
    });

    testWidgets('$name keeps its standard layout', (t) async {
      for (final b in Brightness.values) {
        await pumpCard(
          t,
          card,
          overrides: overrides,
          design: HxDesign.standard,
          brightness: b,
        );
        expect(_figure, findsNothing);
        expect(find.byType(HxDoodle), findsNothing);
      }
    });

    testWidgets('$name fits a half slot and its stack at large text', (
      t,
    ) async {
      final stack = surface == DashboardPill ? 76.0 : 184.0;
      for (final width in [halfCardWidth, 312.0]) {
        for (final height in [null, stack]) {
          await pumpCard(
            t,
            card,
            overrides: overrides,
            width: width,
            height: height,
            textScale: 2,
          );
          expect(t.takeException(), isNull, reason: '$width x $height');
        }
      }
    });
  }

  testWidgets('steps show a bar only when a day was recorded', (t) async {
    await pumpCard(t, const StepsDashboardCard(), overrides: _steps(4500));
    expect(t.widget<BlockFigure>(_figure).progress, 0.5);

    await pumpCard(t, const StepsDashboardCard(), overrides: _steps(null));
    final f = t.widget<BlockFigure>(_figure);
    expect((f.value, f.progress), ('—', null));
    expect(f.hint, 'Sync or log today’s steps');
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets('sleep without a record says so', (t) async {
    await pumpCard(t, const SleepDashboardCard(), overrides: _sleep(null));
    final f = t.widget<BlockFigure>(_figure);
    expect((f.value, f.hint), ('—', 'Sync or log last night’s sleep'));
  });

  testWidgets('a streak with no best has no hint', (t) async {
    await pumpCard(
      t,
      const NutritionStreakCard(),
      overrides: _streaks(Streak.zero),
    );
    final f = t.widget<BlockFigure>(_figure);
    expect((f.value, f.hint), ('0 days', null));
  });

  testWidgets('a volume that fails to load shows no number', (t) async {
    await pumpCard(
      t,
      const WeeklyVolumeMiniCard(),
      overrides: [
        weeklyMuscleVolumeProvider.overrideWith(
          (ref) async => throw StateError('none'),
        ),
      ],
    );
    expect(_figure, findsNothing);
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
  });
}
