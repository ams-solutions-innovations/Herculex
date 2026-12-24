/// Gathers what the daily brief is worked out from, and composes it.
library;

import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/core/utils/units.dart';
import 'package:herculex/design_system/theme/theme_provider.dart';
import 'package:herculex/design_system/tokens/hx_look.dart';
import 'package:herculex/features/analytics/application/analytics_providers.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_inputs.dart';
import 'package:herculex/features/analytics/domain/daily_brief/daily_brief_composer.dart';
import 'package:herculex/features/analytics/domain/muscle_recovery_v3.dart';
import 'package:herculex/features/analytics/domain/training_snapshot.dart';
import 'package:herculex/features/dashboard/application/dashboard_providers.dart';
import 'package:herculex/features/health/application/health_providers.dart';
import 'package:herculex/features/notifications/application/notification_settings_provider.dart';
import 'package:herculex/features/nutrition/application/nutrition_providers.dart';
import 'package:herculex/features/nutrition/domain/meal.dart' show dateIso;
import 'package:herculex/features/physique/application/goal_target_provider.dart';
import 'package:herculex/features/programs/application/programs_providers.dart';
import 'package:herculex/features/programs/data/programs_repository.dart';
import 'package:herculex/features/programs/domain/schedule_status.dart';
import 'package:herculex/features/programs/domain/scheduled_workout_row.dart';
import 'package:herculex/features/programs/domain/session_focus.dart';
import 'package:herculex/features/settings/application/clock_format_provider.dart';
import 'package:herculex/features/sleep/application/sleep_intelligence_providers.dart';
import 'package:herculex/features/sleep/application/sleep_page_providers.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/sleep/data/bedtime_reminder_scheduler.dart';
import 'package:herculex/features/sleep/domain/intelligence/tonight_outlook.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';
import 'package:herculex/features/sleep/domain/sleep_score_engine.dart';
import 'package:herculex/features/workouts/domain/equipment_variants.dart';
import 'package:herculex/features/workouts/domain/one_rep_max.dart';

/// History behind the year trends.
const _historyDays = 365;

/// Nights scored for "your best sleep week".
const _scoredDays = 84;

/// Sets older than this leave nothing to recover from.
const _recoveryDays = 7;

/// How recently a lift must have been trained to count as one of the main
/// ones.
const _mainLiftDays = 90;

/// How far around today the plan is read to know whether there is one.
const _planDaysBack = 14;
const _planDaysAhead = 13;

final bedtimeReminderSchedulerProvider = Provider<BedtimeReminderScheduler>(
  (ref) =>
      BedtimeReminderScheduler(ref.watch(localNotificationsPluginProvider)),
);

/// Whether tonight's reminder is already set.
final bedtimeReminderSetProvider = FutureProvider.autoDispose<bool>(
  (ref) => ref.watch(bedtimeReminderSchedulerProvider).isScheduled(),
);

/// The day a session was last brought forward from Insights, this run.
final swappedTodayProvider = StateProvider<DateTime?>((ref) => null);

/// The days of the last year with food logged.
final briefFoodDaysProvider = StreamProvider.autoDispose<List<FoodDay>>((ref) {
  ref.watch(localDayProvider);
  final today = ref.watch(clockProvider).now().dateOnly;
  return ref
      .watch(nutritionRepositoryProvider)
      .watchDailyTotalsForRange(today.addDays(-_historyDays), today)
      .map(
        (totals) => [
          for (final e in totals.entries)
            if (e.value.kcal > 0)
              (date: DateTime.parse(e.key), proteinG: e.value.proteinG),
        ],
      );
});

final _healthSamplesProvider = StreamProvider.autoDispose(
  (ref) => ref.watch(sleepRepositoryProvider).watchSamples(),
);

final dailyBriefInputsProvider = FutureProvider.autoDispose<DailyBriefInputs>((
  ref,
) async {
  ref.watch(localDayProvider);
  final now = ref.watch(clockProvider).now();
  final snapshot = await ref.watch(trainingSnapshotProvider.future);
  final samples = await ref.watch(_healthSamplesProvider.future);
  final weighIns = await ref.watch(bodyweightHistoryProvider.future);

  return DailyBriefInputs(
    now: now,
    use24h: ref.watch(use24HourClockProvider),
    unit: ref.watch(unitsProvider) == MeasurementUnit.imperial
        ? const BriefWeightUnit(label: 'lb', perKg: 1 / Units.kgPerLb)
        : const BriefWeightUnit(),
    sleep: await _sleep(ref, now),
    recovery: await _recovery(ref, snapshot, now),
    food: await _food(ref, now),
    training: await _training(ref, now),
    weight: BriefWeight(
      goalKg: ref.watch(goalTargetProvider).targetKg,
      logs: [
        for (final w in weighIns)
          (date: DateTime.parse(w.dateIso), value: w.value),
      ],
    ),
    lifts: _lifts(snapshot, now),
    setsByDay: _setsByDay(snapshot, now),
    // Sage sums up the week in the story; Standard keeps its cards.
    weekStory: HxLook.of(ref.watch(appDesignProvider)).insightNotes,
    restingHr: [
      for (final s in samples)
        if (s.kind == 'resting_hr')
          (date: DateTime.parse(s.dateIso), value: s.value),
    ],
  );
});

final dailyBriefProvider = FutureProvider.autoDispose<DailyBrief>(
  (ref) async =>
      composeDailyBrief(await ref.watch(dailyBriefInputsProvider.future)),
);

Future<BriefSleep?> _sleep(Ref ref, DateTime now) async {
  final records = await ref.watch(sleepHistoryProvider(_historyDays).future);
  if (records.isEmpty) return null;
  // The sleep day, not the calendar's: at 00:30 it is still the evening of
  // the date before, with last night's sleep and tonight's bedtime.
  final today = ref.watch(sleepDayProvider).date;
  final todayIso = dateIso(today);
  final need = ref.watch(sleepTargetHoursProvider);
  final report = await ref.watch(sleepIntelligenceProvider(todayIso).future);
  final usuals = await ref.watch(sleepStageUsualsProvider(todayIso).future);
  final checkIn = await ref.watch(sleepCheckInForDayProvider(todayIso).future);
  final wakes = ref.watch(wakePatternProvider).valueOrNull;

  final tomorrow = today.addDays(1);
  final wake = wakes?[tomorrow.weekday - 1].typical;
  final bedBy = wake == null
      ? null
      : suggestedBedtime(
          usualWake: DateTime(
            tomorrow.year,
            tomorrow.month,
            tomorrow.day,
            wake ~/ 60,
            wake % 60,
          ),
          needHours: need,
          debtHours: report.debt.debtHours,
        );

  final scores = <DayValue>[];
  for (final r in records) {
    final date = DateTime.parse(r.dateIso);
    if (date.calendarDaysUntil(today) >= _scoredDays) continue;
    final context = await ref.watch(
      sleepScoreContextProvider(r.dateIso).future,
    );
    scores.add((
      date: date,
      value: SleepScoreEngine.calculate(
        r.copyWith(targetHours: need),
        context: context,
      ).score.toDouble(),
    ));
  }

  final SleepRecord? last = records
      .where((r) => r.dateIso == todayIso)
      .firstOrNull;
  return BriefSleep(
    needHours: need,
    debtHours: report.debt.debtHours,
    lastNightHours: last?.totalHours,
    nights: [
      for (final r in records)
        if (r.totalHours > 0)
          (date: DateTime.parse(r.dateIso), value: r.totalHours),
    ],
    scores: scores,
    bedBy: bedBy,
    bedtimes: [for (final r in records) ?r.bedtime],
    lastDeepMin: report.night?.deepMin,
    usualDeepMin: usuals.deep?.median,
    mood: checkIn.checkIn?.mood,
    reminderSet: await ref.watch(bedtimeReminderSetProvider.future),
  );
}

/// Null without sets in the last week: every muscle would read 100%.
Future<BriefRecovery?> _recovery(
  Ref ref,
  TrainingSnapshot snapshot,
  DateTime now,
) async {
  final trained = snapshot.sets.any((s) {
    final at = s.set.completedAt;
    if (at == null) return false;
    final ago = at.calendarDaysUntil(now);
    return ago >= 0 && ago < _recoveryDays;
  });
  if (!trained) return null;
  final external = await ref.watch(externalWorkoutsProvider.future);
  final history = await ref.watch(daysOfStepHistoryProvider.future);
  final cns = await ref.watch(cnsTrendsProvider.future);
  Map<String, int> at(DateTime asOf) => {
    for (final m in MuscleRecoveryV3.compute(
      snapshot: snapshot,
      externalWorkouts: external,
      asOf: asOf,
      daysOfHealthHistory: history,
    ))
      m.muscle: m.recoveryScore,
  };
  return BriefRecovery(
    scores: at(now),
    tomorrow: at(now.addDays(1)),
    deloadSuggested: cns.deloadSuggested,
  );
}

Future<BriefFood?> _food(Ref ref, DateTime now) async {
  final days = await ref.watch(briefFoodDaysProvider.future);
  final targets = await ref.watch(
    effectiveTargetsProvider(now.dateOnly).future,
  );
  if (days.isEmpty && targets == null) return null;
  return BriefFood(
    proteinTargetG: targets?.proteinG.toDouble() ?? 0,
    days: days,
  );
}

Future<BriefTraining> _training(Ref ref, DateTime now) async {
  final today = now.dateOnly;
  final rows = await ref.watch(
    scheduleRangeProvider(
      ScheduleRange(
        fromIso: dateIso(today.addDays(-_planDaysBack)),
        toIso: dateIso(today.addDays(_planDaysAhead)),
      ),
    ).future,
  );
  final planned = [
    for (final r in rows)
      if (r.status != ScheduleStatus.skipped) r,
  ];
  List<ScheduledWorkoutRow> on(int day) {
    final iso = dateIso(today.addDays(day));
    return [
      for (final r in planned)
        if (r.dateIso == iso) r,
    ];
  }

  final todays = on(0);
  final row =
      todays.where((r) => r.isInProgress).firstOrNull ??
      todays.where((r) => !r.isDone).firstOrNull ??
      todays.lastOrNull;
  final repo = ref.watch(programsRepositoryProvider);
  final session = row == null
      ? null
      : BriefSession(
          scheduleId: row.id,
          title: row.title,
          focus: await repo.readSessionFocus(row),
          isDone: row.isDone,
          isInProgress: row.isInProgress,
          completedSessionId: row.completedSessionId,
        );
  final mayMove =
      session != null &&
      session.focus == SessionFocus.lower &&
      !session.isDone &&
      !session.isInProgress;
  return BriefTraining(
    today: session,
    hasPlan: planned.isNotEmpty,
    swap: mayMove ? await repo.readUpperDaySwap(today) : null,
    swappedToday: ref.watch(swappedTodayProvider) == today,
    nextDays: [
      for (var day = 0; day < 3; day++)
        (
          date: today.addDays(day),
          title: on(day).isEmpty
              ? null
              : on(day).map((r) => r.title).join(' + '),
        ),
    ],
  );
}

/// Working sets per day over the last two weeks, for "this week against the
/// one before".
List<DayValue> _setsByDay(TrainingSnapshot snapshot, DateTime now) {
  final days = <DateTime, int>{};
  for (final s in snapshot.sets) {
    final at = s.set.completedAt;
    if (at == null || s.set.isWarmup) continue;
    final ago = at.calendarDaysUntil(now);
    if (ago < 0 || ago > 13) continue;
    days.update(at.dateOnly, (n) => n + 1, ifAbsent: () => 1);
  }
  return [
    for (final e in days.entries) (date: e.key, value: e.value.toDouble()),
  ];
}

/// Estimated one-rep max per exercise per day, the lifts trained most lately
/// first.
List<BriefLift> _lifts(TrainingSnapshot snapshot, DateTime now) {
  final days = <int, Map<DateTime, double>>{};
  final names = <int, String>{};
  for (final s in snapshot.sets) {
    final at = s.set.completedAt;
    // The same lifts the 1RM card counts: weight for reps.
    if (at == null ||
        at.calendarDaysUntil(now) > _historyDays ||
        !s.metric.isRepBased ||
        !s.metric.isLoaded ||
        isMachineAssistedPullup(s.exercise.slug)) {
      continue;
    }
    final estimate = OneRepMax.estimate(
      weightKg: s.set.weightKg,
      reps: s.set.reps,
    );
    if (estimate == null) continue;
    names[s.exercise.id] = s.exercise.name;
    final of = days.putIfAbsent(s.exercise.id, () => {});
    of[at.dateOnly] = math.max(of[at.dateOnly] ?? 0, estimate);
  }
  int lately(int id) => days[id]!.keys
      .where((d) => d.calendarDaysUntil(now) <= _mainLiftDays)
      .length;
  final ids = days.keys.toList()
    ..sort((a, b) {
      final byLately = lately(b).compareTo(lately(a));
      return byLately != 0
          ? byLately
          : days[b]!.length.compareTo(days[a]!.length);
    });
  return [
    for (final id in ids)
      BriefLift(
        exerciseId: id,
        name: names[id]!,
        points: [
          for (final e in days[id]!.entries) (date: e.key, value: e.value),
        ]..sort((a, b) => a.date.compareTo(b.date)),
      ),
  ];
}
