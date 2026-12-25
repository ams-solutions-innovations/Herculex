import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart' show addTearDown;
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/analytics/application/analytics_providers.dart';
import 'package:herculex/features/analytics/domain/cns_trends.dart';
import 'package:herculex/features/dashboard/application/dashboard_providers.dart';
import 'package:herculex/features/dashboard/application/home_greeting_providers.dart';
import 'package:herculex/features/nutrition/application/nutrition_providers.dart';
import 'package:herculex/features/nutrition/domain/daily_totals.dart';
import 'package:herculex/features/profile/domain/profile.dart';
import 'package:herculex/features/programs/domain/schedule_status.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';
import 'package:herculex/features/workouts/data/scheduled_workout_service.dart';

import 'fake_clock.dart';

/// Shared setup for the Sage Home tests: fake sources with nothing in the
/// database, so a test names only what it cares about.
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

const cns86 = CnsTrendsResult(
  daily: [],
  currentLoad: 0.14,
  deloadSuggested: false,
  acuteWeeklyLoad: 40,
  chronicWeeklyLoad: 40,
);

ProviderContainer container({
  DateTime? now,
  FakeClock? clock,
  List<Override> overrides = const [],
}) {
  final c = ProviderContainer(
    overrides: [
      clockProvider.overrideWithValue(clock ?? FakeClock(now!)),
      // Nutrition reads the database; default it to "nothing logged".
      remainingCaloriesProvider.overrideWith((ref) => null),
      effectiveTargetsProvider.overrideWith((ref, date) async => null),
      baselineTargetsProvider.overrideWith((ref) => null),
      dailyTotalsProvider.overrideWith(
        (ref, date) => Stream.value(DailyTotals.empty),
      ),
      profileProvider.overrideWith((ref) => Stream<Profile?>.value(null)),
      todaySleepProvider.overrideWith(
        (ref) => Stream<SleepRecord?>.value(null),
      ),
      cnsTrendsProvider.overrideWith((ref) async => throw StateError('none')),
      todaysScheduledWorkoutsProvider.overrideWith(
        (ref) => Stream.value(<TodaysScheduledWorkout>[]),
      ),
      trainedOnProvider.overrideWith((ref, day) => Stream.value(false)),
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
  cnsTrendsProvider.overrideWith((ref) async => cns86),
  todaysScheduledWorkoutsProvider.overrideWith(
    (ref) => Stream.value(workouts ?? [workout('Legs')]),
  ),
];
