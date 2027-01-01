import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/theme/theme_provider.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/dashboard/data/dashboard_config_repository.dart';
import 'package:herculex/features/dashboard/domain/calendar_day_summary.dart';
import 'package:herculex/features/dashboard/domain/dashboard_config.dart';
import 'package:herculex/features/dashboard/domain/streaks.dart';
import 'package:herculex/features/health/application/health_providers.dart';
import 'package:herculex/features/nutrition/application/nutrition_providers.dart';
import 'package:herculex/features/nutrition/domain/macro_targets.dart';
import 'package:herculex/features/programs/application/programs_providers.dart';
import 'package:herculex/features/programs/data/programs_repository.dart';
import 'package:herculex/features/programs/domain/scheduled_workout_row.dart';
import 'package:herculex/features/settings/application/first_weekday_provider.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/features/workouts/data/scheduled_workout_service.dart';

final dashboardConfigRepositoryProvider = Provider<DashboardConfigRepository>((
  ref,
) {
  return DashboardConfigRepository(ref.watch(sharedPreferencesProvider));
});

/// Editable dashboard layout (§18). Loaded from prefs; mutations persist
/// immediately and re-emit so the dashboard rebuilds live.
class DashboardConfigNotifier extends Notifier<DashboardConfig> {
  @override
  DashboardConfig build() {
    // Switching design with nothing saved re-reads, so the order follows it.
    final calm = HxLook.of(ref.watch(appDesignProvider)).calmHome;
    return ref.watch(dashboardConfigRepositoryProvider).load(calm: calm);
  }

  void toggleSlot(int index, bool visible) {
    state = state.toggleSlot(index, visible);
    ref.read(dashboardConfigRepositoryProvider).save(state);
  }

  void resize(int index, DashboardWidgetSize size) {
    state = state.resize(index, size);
    ref.read(dashboardConfigRepositoryProvider).save(state);
  }

  void reorder(int oldIndex, int newIndex) {
    state = state.reorder(oldIndex, newIndex);
    ref.read(dashboardConfigRepositoryProvider).save(state);
  }

  void stackSlots(int sourceIndex, int targetIndex) {
    state = state.stackSlots(sourceIndex, targetIndex);
    ref.read(dashboardConfigRepositoryProvider).save(state);
  }

  void stackWidgets(DashboardWidgetType target, DashboardWidgetType added) {
    state = state.stackWidgets(target, added);
    ref.read(dashboardConfigRepositoryProvider).save(state);
  }

  void unstackWidget(DashboardWidgetType type) {
    state = state.unstackWidget(type);
    ref.read(dashboardConfigRepositoryProvider).save(state);
  }
}

final dashboardConfigProvider =
    NotifierProvider<DashboardConfigNotifier, DashboardConfig>(
      DashboardConfigNotifier.new,
    );

/// User-selected card & pill shape style (squircle, pill, compact).
class DashboardCardShapeNotifier extends Notifier<DashboardCardShape> {
  @override
  DashboardCardShape build() {
    return ref.watch(dashboardConfigRepositoryProvider).loadShape();
  }

  void setShape(DashboardCardShape shape) {
    state = shape;
    ref.read(dashboardConfigRepositoryProvider).saveShape(shape);
  }
}

final dashboardCardShapeProvider =
    NotifierProvider<DashboardCardShapeNotifier, DashboardCardShape>(
      DashboardCardShapeNotifier.new,
    );

/// Whether the dashboard is in in-place edit mode (long-press to enter,
/// "Done" to exit) showing per-tile remove/resize controls.
final dashboardEditModeProvider = StateProvider<bool>((ref) => false);

final scheduledWorkoutServiceProvider = Provider<ScheduledWorkoutService>((
  ref,
) {
  return ScheduledWorkoutService(
    ref.watch(appDatabaseProvider),
    ref.watch(clockProvider),
    ref.watch(programsRepositoryProvider),
    ref.watch(templatesRepositoryProvider),
  );
});

/// Today's scheduled workout for the smart launcher (§18). Refreshes when the
/// active workout session changes (so a completed schedule updates).
final todaysScheduledWorkoutsProvider =
    StreamProvider<List<TodaysScheduledWorkout>>((ref) {
      final day = ref.watch(localDayProvider);
      return ref
          .watch(scheduledWorkoutServiceProvider)
          .watchWorkoutsForDay(day);
    });

final todaysScheduledWorkoutProvider = FutureProvider<TodaysScheduledWorkout?>((
  ref,
) {
  return ref
      .watch(todaysScheduledWorkoutsProvider.future)
      .then(ScheduledWorkoutService.primaryWorkout);
});

/// Next scheduled workout for the launcher card (today's plan if available, or nearest upcoming).
final nextScheduledWorkoutProvider = StreamProvider<TodaysScheduledWorkout?>((
  ref,
) {
  final day = ref.watch(localDayProvider);
  return ref.watch(scheduledWorkoutServiceProvider).watchNextWorkout(day);
});

/// Bodyweight history stream for dashboard visualization.
final bodyweightHistoryProvider = StreamProvider<List<BodyMeasurementData>>((
  ref,
) {
  return ref.watch(measurementsRepositoryProvider).watchMetric('bodyweight');
});

/// Active energy burned today, read from HealthKit / Health Connect. This is
/// the "+ Exercise" term of the remaining-calories formula. `null` means the
/// app does not currently have a trusted health read for exercise calories.
final todayExerciseKcalProvider = Provider.autoDispose<double?>((ref) {
  final lastRead = ref.watch(lastDailyHealthReadProvider);
  final activeRead = lastRead?.activeKcal;
  if (activeRead != null && !activeRead.isAvailable) {
    return null;
  }

  final samples = ref.watch(todayHealthSamplesProvider).asData?.value;
  if (samples == null) {
    return null;
  }
  var kcal = 0.0;
  for (final s in samples) {
    if (s.kind == 'active_kcal') {
      kcal += s.value;
    }
  }
  return kcal == 0 ? null : kcal;
});

/// Calories left today: `Goal - Food + Exercise` (§18).
class RemainingCalories {
  final int goal;
  final int food;
  final int exercise;

  const RemainingCalories({
    required this.goal,
    required this.food,
    required this.exercise,
  });

  int get remaining => goal - food + exercise;

  /// Fraction of the (exercise-adjusted) budget consumed, clamped for gauges.
  double get consumedFraction {
    final budget = goal + exercise;
    if (budget <= 0) {
      return 0;
    }
    return (food / budget).clamp(0.0, 1.0);
  }

  bool get isOver => remaining < 0;
}

final remainingCaloriesProvider = Provider.autoDispose<RemainingCalories?>((
  ref,
) {
  final now = ref.watch(clockProvider).now();
  final today = DateTime(now.year, now.month, now.day);

  final totals = ref.watch(dailyTotalsProvider(today)).asData?.value;
  final MacroTargets? targets =
      ref.watch(effectiveTargetsProvider(today)).asData?.value ??
      ref.watch(baselineTargetsProvider);
  if (targets == null) {
    return null;
  }

  final exerciseKcal = ref.watch(todayExerciseKcalProvider)?.round() ?? 0;
  final profile = ref.watch(profileProvider).asData?.value;
  final countBurned = profile?.countBurnedCalories ?? false;
  final baseGoal = countBurned ? (targets.kcal - exerciseKcal) : targets.kcal;

  return RemainingCalories(
    goal: baseGoal,
    food: (totals?.kcal ?? 0).round(),
    exercise: countBurned ? exerciseKcal : 0,
  );
});

/// Days of food logging in a row (§18).
final nutritionStreakProvider = Provider.autoDispose<Streak>((ref) {
  final history = ref.watch(nutritionHistoryProvider).asData?.value;
  if (history == null) {
    return Streak.zero;
  }
  final dates = <DateTime>[];
  for (final entry in history.entries) {
    // Days present but empty (0 kcal) don't count as "logged".
    if (entry.value.kcal <= 0) {
      continue;
    }
    final d = DateTime.tryParse(entry.key);
    if (d != null) {
      dates.add(d);
    }
  }
  return StreakCalculator.daily(dates, ref.watch(clockProvider).now());
});

/// Completed workout sessions in the trailing 12 months, for the streak
/// counter. Kept separate from [recentSessionsProvider], which is capped at 25.
final completedSessionDatesProvider =
    StreamProvider.autoDispose<List<DateTime>>((ref) {
      final db = ref.watch(appDatabaseProvider);
      final from = ref.watch(clockProvider).now().addDays(-366);
      return (db.select(db.workoutSessions)..where(
            (t) =>
                t.endedAt.isNotNull() & t.startedAt.isBiggerOrEqualValue(from),
          ))
          .watch()
          .map((rows) => [for (final r in rows) r.startedAt]);
    });

/// Consecutive training weeks (§18). Weeks rather than days, so a planned rest
/// day doesn't wipe the streak.
final workoutStreakProvider = Provider.autoDispose<Streak>((ref) {
  final dates = ref.watch(completedSessionDatesProvider).asData?.value;
  if (dates == null) {
    return Streak.zero;
  }
  return StreakCalculator.weekly(
    dates,
    ref.watch(clockProvider).now(),
    firstWeekday: ref.watch(firstWeekdayProvider),
  );
});

/// Selected date in the dashboard workout calendar view (defaults to today).
final calendarSelectedDateProvider = StateProvider<DateTime>((ref) {
  final now = ref.read(clockProvider).now();
  return DateTime(now.year, now.month, now.day);
});

enum CalendarViewMode { day, week }

/// Dashboard workout calendar view mode (Day vs Week).
final calendarViewModeProvider = StateProvider<CalendarViewMode>(
  (_) => CalendarViewMode.week,
);

String _isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// Every scheduled session in the 7 days of the week containing [anchorDate],
/// with its display name.
///
/// Only live rows: a deleted schedule (sync tombstone), a session of an
/// archived program, or one whose program day is gone is not part of any
/// plan — the same rule [ScheduledWorkoutService] applies to "today's plan".
/// Skipped sessions stay in, so the day can say it was skipped.
final _weekScheduledWorkoutsProvider =
    StreamProvider.family<List<CalendarScheduleEntry>, DateTime>((
      ref,
      anchorDate,
    ) {
      final db = ref.watch(appDatabaseProvider);
      final programs = ref.watch(programsRepositoryProvider);
      final monday = anchorDate.weekStart(
        firstWeekday: ref.watch(firstWeekdayProvider),
      );
      final dateIsos = [
        for (var i = 0; i < 7; i++)
          _isoDate(DateTime(monday.year, monday.month, monday.day + i)),
      ];

      final sw = db.scheduledWorkouts;
      final pd = db.programDays;
      final pr = db.programs;
      final query =
          db.select(sw).join([
              leftOuterJoin(pd, pd.id.equalsExp(sw.programDayId)),
              leftOuterJoin(pr, pr.id.equalsExp(sw.programId)),
            ])
            ..where(
              sw.dateIso.isIn(dateIsos) &
                  sw.deletedAt.isNull() &
                  (sw.programId.isNull() | pr.archived.equals(false)),
            )
            ..orderBy([
              OrderingTerm.asc(sw.dateIso),
              OrderingTerm.asc(sw.orderIndex),
              OrderingTerm.asc(sw.id),
            ]);

      return db
          .customSelect('SELECT 1', readsFrom: {sw, pd, pr})
          .watch()
          .asyncMap((_) async {
            await programs.ensureOwnWorkouts(monday, monday.addDays(6));
            final rows = await query.get();
            return [
              for (final row in rows)
                if (_isLiveSchedule(row.readTable(sw), row.readTableOrNull(pd)))
                  () {
                    final scheduledRow = ScheduledWorkoutRow(
                      schedule: row.readTable(sw),
                      day: row.readTableOrNull(pd),
                      week: null,
                      program: null,
                    );
                    return CalendarScheduleEntry(
                      schedule: row.readTable(sw),
                      title: scheduledRow.title,
                      icon: scheduledRow.icon,
                    );
                  }(),
            ];
          });
    });

/// A schedule still points at something to train: a one-off plan, or a
/// program day that has not been deleted.
bool _isLiveSchedule(ScheduledWorkoutData schedule, ProgramDayData? day) {
  if (day == null) return schedule.oneOffPlanJson != null;
  return day.deletedAt == null;
}

final _weekCompletedSessionsProvider =
    StreamProvider.family<List<WorkoutSessionData>, DateTime>((
      ref,
      anchorDate,
    ) {
      final db = ref.watch(appDatabaseProvider);
      final startOfWeek = anchorDate.weekStart(
        firstWeekday: ref.watch(firstWeekdayProvider),
      );
      final endOfWeek = DateTime(
        startOfWeek.year,
        startOfWeek.month,
        startOfWeek.day + 7,
      );

      return (db.select(db.workoutSessions)..where(
            (t) =>
                t.startedAt.isBiggerOrEqualValue(startOfWeek) &
                t.startedAt.isSmallerThanValue(endOfWeek) &
                t.endedAt.isNotNull() &
                t.deletedAt.isNull(),
          ))
          .watch();
    });

/// Stream of calendar day summaries for the 7 days of the week containing [anchorDate].
final weekCalendarSummaryProvider =
    Provider.family<AsyncValue<List<CalendarDaySummary>>, DateTime>((
      ref,
      anchorDate,
    ) {
      final schedulesAsync = ref.watch(
        _weekScheduledWorkoutsProvider(anchorDate),
      );
      final sessionsAsync = ref.watch(
        _weekCompletedSessionsProvider(anchorDate),
      );

      if (schedulesAsync.isLoading || sessionsAsync.isLoading) {
        return const AsyncLoading();
      }
      if (schedulesAsync.hasError) {
        return AsyncError(schedulesAsync.error!, schedulesAsync.stackTrace!);
      }
      if (sessionsAsync.hasError) {
        return AsyncError(sessionsAsync.error!, sessionsAsync.stackTrace!);
      }

      final schedules = schedulesAsync.requireValue;
      final sessions = sessionsAsync.requireValue;

      // Calendar days, not `Duration(days: n)` steps — those land an hour off
      // across a DST change and then match the wrong date.
      final monday = anchorDate.weekStart(
        firstWeekday: ref.watch(firstWeekdayProvider),
      );
      final todayIso = _isoDate(ref.watch(localDayProvider));

      final result = List.generate(7, (i) {
        final date = DateTime(monday.year, monday.month, monday.day + i);
        final iso = _isoDate(date);
        final daySessions = sessions
            .where(
              (s) =>
                  s.startedAt.year == date.year &&
                  s.startedAt.month == date.month &&
                  s.startedAt.day == date.day,
            )
            .toList();

        return CalendarDaySummary(
          date: date,
          dateIso: iso,
          isToday: iso == todayIso,
          scheduled: schedules.where((s) => s.schedule.dateIso == iso).toList(),
          completedSessions: daySessions,
        );
      });

      return AsyncData(result);
    });
