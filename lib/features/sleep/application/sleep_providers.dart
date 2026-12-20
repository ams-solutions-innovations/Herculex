// Riverpod application providers for sleep management, recovery scores, and lifting correlations.

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/features/analytics/application/analytics_providers.dart';
import 'package:herculex/features/nutrition/domain/meal.dart' show dateIso;
import 'package:herculex/features/sleep/data/sleep_check_in_repository.dart';
import 'package:herculex/features/sleep/data/sleep_repository.dart';
import 'package:herculex/features/sleep/data/sleep_tags_repository.dart';
import 'package:herculex/features/sleep/domain/intelligence/intelligence_params.dart';
import 'package:herculex/features/sleep/domain/sleep_check_in.dart';
import 'package:herculex/features/sleep/domain/sleep_day.dart';
import 'package:herculex/features/sleep/domain/sleep_lifting_correlation.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';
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

/// The one instance every rating goes through, so its listeners hear it.
final sleepCheckInRepositoryProvider = Provider<SleepCheckInRepository>((ref) {
  final repo = SleepCheckInRepository(ref.watch(sharedPreferencesProvider));
  ref.onDispose(repo.dispose);
  return repo;
});

/// What is known about one morning: its rating, or that it was skipped.
typedef SleepCheckInDay = ({SleepCheckIn? checkIn, bool skipped});

/// The check-in of the night filed under a `dateIso`, live.
final sleepCheckInForDayProvider = StreamProvider.autoDispose
    .family<SleepCheckInDay, String>((ref, night) {
      final repo = ref.watch(sleepCheckInRepositoryProvider);
      return _readOnChange(
        repo.changes,
        () => (checkIn: repo.forDate(night), skipped: repo.isSkipped(night)),
      );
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

/// The sleep record of the night filed under a `dateIso`, live.
final sleepRecordForNightProvider = StreamProvider.family<SleepRecord?, String>(
  (ref, night) => ref.watch(sleepRepositoryProvider).watchSleepForDate(night),
);

/// How far back the weekday wake pattern looks: habits older than this are
/// not who the user is now.
const wakePatternDays = 180;

/// When the user usually wakes on each day of the week.
final wakePatternProvider = Provider<AsyncValue<List<WeekdayWake>>>(
  (ref) =>
      ref.watch(sleepHistoryProvider(wakePatternDays)).whenData(wakeByWeekday),
);

/// Which day the Sleep page is on, and whether it is evening or morning.
///
/// The one place the clock becomes a sleep day: it asks [sleepDayFor] and
/// nothing else compares the calendar date with a night. It reads again at
/// midnight, at the cut-off, when the evening starts, and the moment the last
/// sleep ends, or when a record turns up that ended after midnight.
///
/// Not auto-disposed: one clock for the whole app, and a screen leaving does
/// not stop it ticking.
final sleepDayProvider = NotifierProvider<SleepDayNotifier, SleepDay>(
  SleepDayNotifier.new,
);

class SleepDayNotifier extends Notifier<SleepDay> {
  Timer? _timer;

  /// Read again at every boundary, told only when the day really changed.
  @override
  bool updateShouldNotify(SleepDay previous, SleepDay next) => previous != next;

  @override
  SleepDay build() {
    final clock = ref.watch(clockProvider);
    ref.onDispose(() => _timer?.cancel());
    final now = clock.now();
    // A sleep that ended after midnight is filed under the new date.
    final record = ref
        .watch(sleepRecordForNightProvider(dateIso(now)))
        .valueOrNull;
    final lastSleep = _spanOf(record);
    _scheduleNext(now, lastSleep);
    return sleepDayFor(now, lastSleep: lastSleep);
  }

  void _scheduleNext(DateTime now, SleepSpan? lastSleep) {
    _timer?.cancel();
    final today = now.dateOnly;
    final next =
        [
              today.addDays(1),
              DateTime(
                today.year,
                today.month,
                today.day,
                defaultSleepDayCutoffHour,
              ),
              DateTime(
                today.year,
                today.month,
                today.day,
                SleepIntelligenceParams.outlookFromHour,
              ),
              ?lastSleep?.end,
            ]
            .where((t) => t.isAfter(now))
            .fold<DateTime?>(
              null,
              (soonest, t) =>
                  soonest == null || t.isBefore(soonest) ? t : soonest,
            );
    if (next == null) return;
    _timer = Timer(next.difference(now), ref.invalidateSelf);
  }

  /// Bed to wake of [record]; null without a wake time. A record with no bed
  /// time starts as long before the wake as it says it slept.
  static SleepSpan? _spanOf(SleepRecord? record) {
    final wake = record?.wakeTime;
    if (record == null || wake == null) return null;
    return SleepSpan(
      start:
          record.bedtime ??
          wake.subtract(Duration(minutes: (record.totalHours * 60).round())),
      end: wake,
    );
  }
}

/// The sleep date shown on the Sleep page. It starts on, and follows, the
/// current [sleepDayProvider] date, so the page opens on tonight's evening at
/// 00:30 and on the new morning from the cut-off.
final selectedSleepDateProvider = StateProvider<DateTime>(
  (ref) => ref.watch(sleepDayProvider.select((day) => day.date)),
);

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

/// What last night means for today's lifting, or null while no night is
/// recorded: there is nothing to base a suggestion on.
final todayWeightliftingImpactProvider = Provider<SleepWeightliftingImpact?>((
  ref,
) {
  final record = ref.watch(todaySleepProvider).valueOrNull;
  if (record == null) return null;
  return liftingImpactFor(
    record,
    goalHours: ref.watch(sleepTargetHoursProvider),
  );
});

/// Lifting adjustments for a recorded night, its debt measured against the
/// user's goal.
SleepWeightliftingImpact liftingImpactFor(
  SleepRecord record, {
  required double goalHours,
  int? sleepScore,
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
  sleepScore: sleepScore,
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
