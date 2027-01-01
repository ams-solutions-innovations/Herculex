import 'dart:async';
import 'dart:math' as math;

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/analytics/application/analytics_providers.dart';
import 'package:herculex/features/dashboard/application/dashboard_providers.dart';
import 'package:herculex/features/dashboard/domain/home_greeting.dart';
import 'package:herculex/features/nutrition/application/nutrition_providers.dart';
import 'package:herculex/features/programs/domain/schedule_status.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/workouts/data/scheduled_workout_service.dart';

/// Whether a workout was finished on [day], planned or not: one added from the
/// health store or logged on the spot counts. Mini workouts do not; a set of
/// push-ups leaves a rest day a rest day.
Stream<bool> watchTrainedOn(AppDatabase db, DateTime day) =>
    (db.select(db.workoutSessions)
          ..where(
            (t) =>
                t.endedAt.isNotNull() &
                t.deletedAt.isNull() &
                t.microWorkoutId.isNull() &
                t.startedAt.isBiggerOrEqualValue(day) &
                t.startedAt.isSmallerThanValue(day.addDays(1)),
          )
          ..limit(1))
        .watch()
        .map((rows) => rows.isNotEmpty)
        .distinct();

final trainedOnProvider = StreamProvider.autoDispose.family<bool, DateTime>(
  (ref, day) => watchTrainedOn(ref.watch(appDatabaseProvider), day),
);

final homePendingWorkoutProvider =
    Provider.autoDispose<TodaysScheduledWorkout?>((ref) {
      final scheduled =
          ref.watch(todaysScheduledWorkoutsProvider).valueOrNull ?? const [];
      return ScheduledWorkoutService.primaryWorkout([
        for (final workout in scheduled)
          if (workout.programDay?.isRest != true &&
              ScheduleStatus.isOpen(workout.schedule.status))
            workout,
      ]);
    });

/// What the Home card is written from, read out of providers the app already
/// has. A loading or failed source counts as "no data" for its field: this
/// provider never throws and is never loading.
final homeGreetingInputProvider = Provider.autoDispose<HomeGreetingInput>((
  ref,
) {
  final now = ref.watch(clockProvider).now();
  final today = DateTime(now.year, now.month, now.day);

  // Home stays open all day: read again at the top of every minute, so the
  // time of day, the band and the drawing never go stale.
  final tick = Timer(
    Duration(seconds: 60 - now.second, milliseconds: -now.millisecond),
    ref.invalidateSelf,
  );
  ref.onDispose(tick.cancel);

  final name = ref.watch(profileProvider).valueOrNull?.name?.trim() ?? '';
  final firstName = name.isEmpty ? '' : name.split(RegExp(r'\s+')).first;

  final hours = ref.watch(todaySleepProvider).valueOrNull?.totalHours;
  final sleepMinutes = hours == null || hours <= 0
      ? null
      : (hours * 60).round();

  // No training load yet reads as a perfect 100%; that is "nothing known",
  // not good news, so it stays out of the card.
  final cns = ref.watch(cnsTrendsProvider).valueOrNull;
  final hasLoad =
      cns != null && (cns.acuteWeeklyLoad > 0 || cns.chronicWeeklyLoad > 0);
  final readiness = hasLoad ? cns.readiness * 100 : null;

  final scheduled =
      (ref.watch(todaysScheduledWorkoutsProvider).valueOrNull ?? const [])
          .where((w) => !(w.programDay?.isRest ?? false))
          .toList();
  final pending = ref.watch(homePendingWorkoutProvider);
  final trained = ref.watch(trainedOnProvider(today)).valueOrNull ?? false;

  final remaining = ref.watch(remainingCaloriesProvider);
  final targets =
      ref.watch(effectiveTargetsProvider(today)).valueOrNull ??
      ref.watch(baselineTargetsProvider);
  final eaten = ref.watch(dailyTotalsProvider(today)).valueOrNull;
  final proteinLeft = targets == null
      ? null
      : math.max(0, targets.proteinG - (eaten?.proteinG ?? 0));

  return HomeGreetingInput(
    now: now,
    firstName: firstName,
    sleepMinutes: sleepMinutes,
    readiness: readiness,
    plannedWorkout: pending?.title,
    workoutDone: pending == null && (trained || scheduled.any((w) => w.isDone)),
    kcalLeft: remaining?.remaining,
    proteinLeftG: proteinLeft,
  );
});

final homeGreetingProvider = Provider.autoDispose<HomeGreeting>(
  (ref) => composeHomeGreeting(ref.watch(homeGreetingInputProvider)),
);
