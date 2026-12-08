// Riverpod application providers for sleep management, recovery scores, and lifting correlations.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/features/analytics/application/analytics_providers.dart';
import 'package:herculex/features/nutrition/domain/meal.dart' show dateIso;
import 'package:herculex/features/sleep/data/sleep_repository.dart';
import 'package:herculex/features/sleep/data/sleep_tags_repository.dart';
import 'package:herculex/features/sleep/domain/sleep_lifting_correlation.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';
import 'package:herculex/features/sleep/domain/sleep_score_engine.dart';
import 'package:herculex/features/sleep/domain/sleep_tag.dart';
import 'package:herculex/features/sleep/domain/sleep_weightlifting_impact.dart';
import 'package:herculex/features/sleep/domain/wake_pattern.dart';

/// Provides the active [SleepRepository] instance wired with [AppDatabase] and [Clock].
final sleepRepositoryProvider = Provider<SleepRepository>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final clock = ref.watch(clockProvider);
  final tags = ref.watch(sleepTagsRepositoryProvider);
  return SleepRepository(db, clock, tags: tags);
});

/// The one instance every tag write goes through, so its listeners hear it.
final sleepTagsRepositoryProvider = Provider<SleepTagsRepository>((ref) {
  final repo = SleepTagsRepository(ref.watch(sharedPreferencesProvider));
  ref.onDispose(repo.dispose);
  return repo;
});

/// The evening tags of the night filed under a `dateIso`.
final sleepTagsForNightProvider = StreamProvider.family<Set<SleepTag>, String>((
  ref,
  night,
) {
  final repo = ref.watch(sleepTagsRepositoryProvider);
  return _readOnChange(repo.changes, () => repo.tagsFor(night));
});

/// How far back the evening tags are read: the same half year as the wake
/// pattern.
const sleepTagsDays = 180;

/// Every tagged night of the last [sleepTagsDays] days, by `dateIso`.
final allSleepTagsProvider = StreamProvider<Map<String, Set<SleepTag>>>((ref) {
  final repo = ref.watch(sleepTagsRepositoryProvider);
  final clock = ref.watch(clockProvider);
  return _readOnChange(
    repo.changes,
    () => repo.allSince(dateIso(clock.now().addDays(-sleepTagsDays))),
  );
});

/// [read] now and again after every change. It listens before the first read,
/// so a write made in between is not missed.
Stream<T> _readOnChange<T>(Stream<void> changes, T Function() read) =>
    Stream.multi((controller) {
      final subscription = changes.listen(
        (_) => controller.add(read()),
        onDone: controller.close,
      );
      controller.onCancel = subscription.cancel;
      controller.add(read());
    });

/// Watches the current calendar day's sleep record as a reactive stream.
final todaySleepProvider = StreamProvider<SleepRecord?>((ref) {
  final repo = ref.watch(sleepRepositoryProvider);
  return repo.watchTodaySleep();
});

/// Past [days] of sleep history, live: the health import writes in the
/// background, often after the screen is already open.
final sleepHistoryProvider = StreamProvider.family<List<SleepRecord>, int>(
  (ref, days) => ref.watch(sleepRepositoryProvider).watchSleepHistory(days),
);

/// How far back the weekday wake pattern looks: habits older than this are
/// not who the user is now.
const wakePatternDays = 180;

/// When the user usually wakes on each day of the week.
final wakePatternProvider = Provider<AsyncValue<List<WeekdayWake>>>(
  (ref) =>
      ref.watch(sleepHistoryProvider(wakePatternDays)).whenData(wakeByWeekday),
);

/// Currently selected calendar date in sleep analysis views.
final selectedSleepDateProvider = StateProvider<DateTime>((ref) {
  final clock = ref.watch(clockProvider);
  return clock.now();
});

/// The user's nightly sleep goal in hours, kept on this phone and synced with
/// the account.
class SleepGoalController extends Notifier<double> {
  static const prefsKey = 'sleep_goal_hours_v1';

  /// Heuristic: the common adult starting point until the user picks their own.
  static const defaultHours = 8.0;

  /// Heuristic: the widest range still offered as a nightly goal.
  static const minHours = 5.0;
  static const maxHours = 11.0;

  /// Heuristic: quarter hours are as finely as anyone plans a night.
  static const stepHours = 0.25;

  @override
  double build() {
    // Any number: the web build syncs a whole-hour goal as an int, which
    // getDouble would throw on.
    final stored = ref.watch(sharedPreferencesProvider).get(prefsKey);
    return stored is num ? _normalize(stored.toDouble()) : defaultHours;
  }

  Future<void> set(double hours) async {
    final goal = _normalize(hours);
    await ref.read(sharedPreferencesProvider).setDouble(prefsKey, goal);
    state = goal;
  }

  static double _normalize(double hours) =>
      (hours.clamp(minHours, maxHours) / stepHours).round() * stepHours;
}

/// The sleep need every sleep calculation reads; see [SleepGoalController].
final sleepTargetHoursProvider = NotifierProvider<SleepGoalController, double>(
  SleepGoalController.new,
);

/// Provides the sleep record for the currently selected date.
final selectedSleepRecordProvider = StreamProvider<SleepRecord?>((ref) {
  final selectedDate = ref.watch(selectedSleepDateProvider);
  final y = selectedDate.year.toString().padLeft(4, '0');
  final m = selectedDate.month.toString().padLeft(2, '0');
  final d = selectedDate.day.toString().padLeft(2, '0');
  final dateIso = '$y-$m-$d';
  return ref.watch(sleepRepositoryProvider).watchSleepForDate(dateIso);
});

/// Computes the physiological [SleepRecoveryScore] for today's sleep session.
final todaySleepScoreProvider = Provider<SleepRecoveryScore?>((ref) {
  final sleepAsync = ref.watch(todaySleepProvider);
  final target = ref.watch(sleepTargetHoursProvider);
  final record = sleepAsync.valueOrNull;
  if (record == null) {
    return null;
  }
  final adjusted = record.targetHours == target
      ? record
      : record.copyWith(targetHours: target);
  return SleepScoreEngine.calculate(adjusted);
});

/// Computes the athletic and neuromuscular impact of today's sleep on weightlifting.
final todayWeightliftingImpactProvider = Provider<SleepWeightliftingImpact>((
  ref,
) {
  final sleepAsync = ref.watch(todaySleepProvider);
  final target = ref.watch(sleepTargetHoursProvider);
  final record = sleepAsync.valueOrNull;

  if (record == null) {
    // No night recorded: a neutral full night, not the goal, so a short goal
    // never reads as a short night.
    return SleepWeightliftingEngine.evaluate(
      sleepHours: SleepGoalController.defaultHours,
    );
  }

  return liftingImpactFor(record, goalHours: target);
});

/// Lifting adjustments for a recorded night, its debt measured against the
/// user's goal.
SleepWeightliftingImpact liftingImpactFor(
  SleepRecord record, {
  required double goalHours,
}) => SleepWeightliftingEngine.evaluate(
  sleepHours: record.totalHours,
  deepSleepHours: record.stages != null
      ? record.stages!.deepMinutes / 60.0
      : null,
  remSleepHours: record.stages != null
      ? record.stages!.remMinutes / 60.0
      : null,
  sleepDebt: record.copyWith(targetHours: goalHours).sleepDebtHours,
  restingHr: record.restingHr,
);

final _healthSamplesProvider = StreamProvider(
  (ref) => ref.watch(sleepRepositoryProvider).watchSamples(),
);

/// Correlates historical sleep hours with gym session performance (RPE and tonnage).
final sleepLiftingCorrelationProvider = FutureProvider<SleepLiftingCorrelation>(
  (ref) async {
    final healthSamples = await ref.watch(_healthSamplesProvider.future);
    final snapshot = await ref.watch(trainingSnapshotProvider.future);

    return SleepLiftingCorrelation.compute(
      healthSamples: healthSamples,
      resolvedSets: snapshot.sets,
    );
  },
);
