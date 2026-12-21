import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/analytics/application/analytics_providers.dart';
import 'package:herculex/features/analytics/domain/cns_trends.dart';
import 'package:herculex/features/dashboard/application/dashboard_providers.dart';
import 'package:herculex/features/dashboard/application/home_greeting_providers.dart';
import 'package:herculex/features/nutrition/application/nutrition_providers.dart';
import 'package:herculex/features/nutrition/domain/daily_totals.dart';
import 'package:herculex/features/nutrition/domain/macro_targets.dart';
import 'package:herculex/features/profile/domain/profile.dart';
import 'package:herculex/features/programs/domain/schedule_status.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';
import 'package:herculex/features/workouts/data/scheduled_workout_service.dart';

import '../../support/fake_clock.dart';

TodaysScheduledWorkout workout(String name, {String? status}) =>
    TodaysScheduledWorkout(
      schedule: ScheduledWorkoutData(
        id: 1,
        programDayId: 1,
        dateIso: '2026-12-19',
        status: status ?? ScheduleStatus.planned,
        orderIndex: 0,
        occurrenceIndex: 0,
        updatedAt: DateTime(2026, 12, 1),
      ),
      programDay: ProgramDayData(
        id: 1,
        programWeekId: 1,
        dayOfWeek: 6,
        name: name,
        isRest: false,
        stressRole: 'mixed',
        orderIndex: 0,
        updatedAt: DateTime(2026, 12, 1),
      ),
      exerciseCount: 5,
    );

const _cns86 = CnsTrendsResult(
  daily: [],
  currentLoad: 0.14,
  deloadSuggested: false,
  acuteWeeklyLoad: 40,
  chronicWeeklyLoad: 40,
);

ProviderContainer container({
  required DateTime now,
  List<Override> overrides = const [],
}) {
  final c = ProviderContainer(
    overrides: [
      clockProvider.overrideWithValue(FakeClock(now)),
      // Nutrition reads the database; default it to "nothing logged".
      remainingCaloriesProvider.overrideWith((ref) => null),
      effectiveTargetsProvider.overrideWith((ref, date) async => null),
      baselineTargetsProvider.overrideWith((ref) => null),
      dailyTotalsProvider.overrideWith(
        (ref, date) => Stream.value(DailyTotals.empty),
      ),
      ...overrides,
    ],
  );
  addTearDown(c.dispose);
  return c;
}

List<Override> morning({List<TodaysScheduledWorkout>? workouts}) => [
  profileProvider.overrideWith(
    (ref) => Stream.value(
      const Profile(
        name: 'Aleks Bojić',
        goal: FitnessGoal.muscleGain,
        activityLevel: ActivityLevel.lightlyActive,
      ),
    ),
  ),
  todaySleepProvider.overrideWith(
    (ref) =>
        Stream.value(const SleepRecord(dateIso: '2026-12-19', totalHours: 7.5)),
  ),
  cnsTrendsProvider.overrideWith((ref) async => _cns86),
  todaysScheduledWorkoutsProvider.overrideWith(
    (ref) => Stream.value(workouts ?? [workout('Legs')]),
  ),
];

Future<void> settle(ProviderContainer c) async {
  c.listen(homeGreetingProvider, (_, _) {});
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}

void main() {
  final now = DateTime(2026, 12, 19, 7, 24);

  test('uses first name, sleep, readiness and the planned workout', () async {
    final c = container(now: now, overrides: morning());
    await settle(c);
    final g = c.read(homeGreetingProvider);
    expect(g.headline, 'Good morning, Aleks.');
    expect(g.sentence, 'Slept 7h 30, and Legs is on.');
    expect(g.chip, 'Readiness 86');
  });

  test('a failing or loading source is treated as no data', () async {
    final c = container(
      now: now,
      overrides: [
        cnsTrendsProvider.overrideWith((ref) async => throw StateError('x')),
        todaySleepProvider.overrideWith(
          (ref) => StreamController<SleepRecord?>().stream,
        ),
        todaysScheduledWorkoutsProvider.overrideWith(
          (ref) => Stream<List<TodaysScheduledWorkout>>.error('boom'),
        ),
        profileProvider.overrideWith((ref) => Stream<Profile?>.value(null)),
      ],
    );
    await settle(c);
    final g = c.read(homeGreetingProvider);
    expect(g.headline, 'Rest day, well earned.');
    expect(g.sentence, 'Walk, eat, sleep.');
    expect(g.chip, isNull);
  });

  test(
    'a new account with no training history has no readiness figure',
    () async {
      const empty = CnsTrendsResult(
        daily: [],
        currentLoad: 0,
        deloadSuggested: false,
        acuteWeeklyLoad: 0,
        chronicWeeklyLoad: 0,
      );
      final c = container(
        now: now,
        overrides: [
          ...morning(),
          cnsTrendsProvider.overrideWith((ref) async => empty),
        ],
      );
      await settle(c);
      expect(c.read(homeGreetingProvider).chip, isNull);
      expect(c.read(homeGreetingProvider).pose, isNull);
    },
  );

  test('a finished workout is not planned', () async {
    final c = container(
      now: now,
      overrides: morning(
        workouts: [workout('Legs', status: ScheduleStatus.done)],
      ),
    );
    await settle(c);
    final g = c.read(homeGreetingProvider);
    expect(g.headline, 'Rest day, well earned.');
    expect(g.actionLabel, 'See recovery');
  });

  group('protein left', () {
    List<Override> lunch(double eaten) => [
      ...morning(),
      remainingCaloriesProvider.overrideWith(
        (ref) => const RemainingCalories(goal: 2000, food: 840, exercise: 0),
      ),
      effectiveTargetsProvider.overrideWith(
        (ref, date) async => const MacroTargets(
          kcal: 2000,
          proteinG: 160,
          carbsG: 200,
          fatG: 60,
        ),
      ),
      dailyTotalsProvider.overrideWith(
        (ref, date) => Stream.value(DailyTotals(kcal: 840, proteinG: eaten)),
      ),
    ];

    test('is goal minus eaten', () async {
      final c = container(
        now: DateTime(2026, 12, 19, 12, 30),
        overrides: lunch(110),
      );
      await settle(c);
      final g = c.read(homeGreetingProvider);
      expect(g.sentence, '1,160 kcal left, and protein is the one to chase.');
      expect(g.chip, '50 g protein to go');
    });

    test('is never negative', () async {
      final c = container(
        now: DateTime(2026, 12, 19, 12, 30),
        overrides: lunch(200),
      );
      await settle(c);
      expect(c.read(homeGreetingProvider).chip, isNull);
    });
  });
}
