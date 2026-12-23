// Riverpod providers feeding the sleep-intelligence engine: the nights with
// their vitals, the day before each night, and the patterns found in them.

import 'dart:async';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/design_system/theme/theme_provider.dart';
import 'package:herculex/features/analytics/domain/insights/confidence.dart';
import 'package:herculex/features/fasting/application/fasting_providers.dart';
import 'package:herculex/features/health/application/cycle_providers.dart';
import 'package:herculex/features/health/domain/night_biometrics.dart';
import 'package:herculex/features/nutrition/application/nutrition_providers.dart';
import 'package:herculex/features/nutrition/domain/meal.dart' show dateIso;
import 'package:herculex/features/settings/application/clock_format_provider.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/sleep/data/day_inputs_repository.dart';
import 'package:herculex/features/sleep/data/night_biometrics_store.dart';
import 'package:herculex/features/sleep/data/sleep_trial_repository.dart';
import 'package:herculex/features/sleep/domain/intelligence/day_exposure.dart';
import 'package:herculex/features/sleep/domain/intelligence/hrv_trend.dart';
import 'package:herculex/features/sleep/domain/intelligence/intelligence_params.dart';
import 'package:herculex/features/sleep/domain/intelligence/iso_day.dart';
import 'package:herculex/features/sleep/domain/intelligence/metric_deviation.dart';
import 'package:herculex/features/sleep/domain/intelligence/night_features.dart';
import 'package:herculex/features/sleep/domain/intelligence/personal_patterns.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_debt.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_insight_composer.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_intelligence_report.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_rhythm.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_trial.dart';
import 'package:herculex/features/sleep/domain/intelligence/stage_baseline.dart';
import 'package:herculex/features/sleep/domain/intelligence/strain_assessment.dart';
import 'package:herculex/features/sleep/domain/intelligence/tonight_outlook.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';
import 'package:herculex/features/sleep/domain/sleep_score_engine.dart';
import 'package:herculex/features/sleep/domain/sleep_tag.dart';
import 'package:herculex/features/sleep/domain/wake_pattern.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';

/// How many days back the engine reads: a half year, the same as the wake
/// pattern.
const sleepIntelligenceDays = 180;

final nightBiometricsStoreProvider = Provider<NightBiometricsStore>(
  (ref) => NightBiometricsStore(ref.watch(appDatabaseProvider)),
);

/// The vitals of the night picked on the sleep page.
final selectedNightBiometricsProvider = StreamProvider<NightBiometrics?>(
  (ref) => ref
      .watch(nightBiometricsStoreProvider)
      .watchFor(dateIso(ref.watch(selectedSleepDateProvider))),
);

final dayInputsRepositoryProvider = Provider<DayInputsRepository>(
  (ref) => DayInputsRepository(
    db: ref.watch(appDatabaseProvider),
    nutrition: ref.watch(nutritionRepositoryProvider),
    fasting: ref.watch(fastingRepositoryProvider),
    sleep: ref.watch(sleepRepositoryProvider),
    cycle: ref.watch(cycleRepositoryProvider),
    tags: ref.watch(sleepTagsRepositoryProvider),
  ),
);

/// The last [sleepIntelligenceDays] nights joined with their vitals, oldest
/// first, again whenever a night or its vitals are written.
final nightFeaturesProvider = StreamProvider<List<NightFeatures>>((ref) {
  final sleep = ref.watch(sleepRepositoryProvider);
  final vitals = ref.watch(nightBiometricsStoreProvider);
  final fromIso = dateIso(
    ref.watch(clockProvider).now().addDays(-sleepIntelligenceDays),
  );
  return _combineLatest(
    sleep.watchSleepHistory(sleepIntelligenceDays),
    vitals.watchSince(fromIso),
    (records, nights) =>
        joinNights(records, {for (final n in nights) n.dateIso: n}),
  );
});

/// Counts the tag writes made through the repository. It emits nothing until
/// the first one, so watching it never changes a build that is under way.
final _sleepTagWritesProvider = StreamProvider<int>((ref) {
  var writes = 0;
  return ref.watch(sleepTagsRepositoryProvider).changes.map((_) => ++writes);
});

/// What is known about the day before each night, by the night's `dateIso`.
/// Recomputed when a night is written and when a tag changes.
final dayInputsProvider = FutureProvider<Map<String, DayInputs>>((ref) async {
  // Only the change matters: the repository reads the tags itself.
  ref.watch(_sleepTagWritesProvider);
  final nights = await ref.watch(nightFeaturesProvider.future);
  return ref
      .watch(dayInputsRepositoryProvider)
      .forNights(
        [for (final n in nights) n.dateIso],
        bedtimes: {for (final n in nights) n.dateIso: n.bedtime},
      );
});

/// The user's own thresholds for a big dinner, a salty day and so on, from
/// the same days.
final personalNormsProvider = FutureProvider<PersonalNorms>(
  (ref) async => personalNorms(
    (await ref.watch(dayInputsProvider.future)).values.toList(),
  ),
);

/// What happened in the day before each night, by the night's `dateIso`.
final dayExposuresProvider = FutureProvider<Map<String, Set<DayExposure>>>((
  ref,
) async {
  final inputs = await ref.watch(dayInputsProvider.future);
  final norms = await ref.watch(personalNormsProvider.future);
  return {for (final e in inputs.entries) e.key: exposuresFor(e.value, norms)};
});

/// The user's own patterns, strongest first as the engine returns them. The
/// permutation tests run off the main thread.
final personalPatternsProvider = FutureProvider<List<PersonalPattern>>((
  ref,
) async {
  // Read before the first await, so a change of design is never missed.
  final floored = ref.watch(appDesignProvider).isSimplified;
  final nights = await ref.watch(nightFeaturesProvider.future);
  final exposures = await ref.watch(dayExposuresProvider.future);
  final job = _PatternJob(
    nights: nights,
    exposures: exposures,
    asOfIso: dateIso(ref.watch(clockProvider).now()),
  );
  final found = await compute(_findPatterns, job);
  if (!floored) return found;
  // A simplified design claims nothing on under two weeks of data.
  return [
    for (final p in found)
      if (patternConfidence(p) != Confidence.hidden) p,
  ];
});

class _PatternJob {
  const _PatternJob({
    required this.nights,
    required this.exposures,
    required this.asOfIso,
  });

  final List<NightFeatures> nights;
  final Map<String, Set<DayExposure>> exposures;
  final String asOfIso;
}

List<PersonalPattern> _findPatterns(_PatternJob job) => findPersonalPatterns(
  nights: job.nights,
  exposuresByNight: job.exposures,
  asOfIso: job.asOfIso,
);

/// [combine] of the latest value of each stream, once both have one.
Stream<R> _combineLatest<A, B, R>(
  Stream<A> a,
  Stream<B> b,
  R Function(A, B) combine,
) => Stream.multi((controller) {
  late A latestA;
  late B latestB;
  var hasA = false;
  var hasB = false;
  void emit() {
    if (hasA && hasB) controller.add(combine(latestA, latestB));
  }

  final subA = a.listen((value) {
    latestA = value;
    hasA = true;
    emit();
  }, onError: controller.addError);
  final subB = b.listen((value) {
    latestB = value;
    hasB = true;
    emit();
  }, onError: controller.addError);
  controller.onCancel = () async {
    await subA.cancel();
    await subB.cancel();
  };
});

// ── Today and tonight ──────────────────────────────────────────────────────

/// The usual bedtime of the evening that began on [eveningDate] (the sleep
/// day's date) as a moment: before noon on the clock it falls after midnight,
/// so on the next date. Null while the rhythm has no usual bedtime.
DateTime? usualBedtimeTonight(SleepRhythm rhythm, DateTime eveningDate) {
  final minute = rhythm.usualBedtimeMinute;
  if (minute == null) return null;
  final day = minute >= 12 * 60 ? eveningDate : eveningDate.addDays(1);
  return DateTime(day.year, day.month, day.day, 0, minute);
}

/// What today holds so far, for tonight's outlook: read again when today's
/// food or training changes. The night it leads into is filed under tomorrow.
final tonightExposuresProvider = FutureProvider<Set<DayExposure>>((ref) async {
  // The evening's date, not the calendar's: at 00:30 it is still the day
  // whose food and training the night follows.
  final today = ref.watch(sleepDayProvider).date;
  final tomorrow = dateIso(today.addDays(1));
  // Awaited, so the first emission is part of this build and only later ones
  // (a meal logged, a session saved) read it again.
  await ref.watch(entriesForDateProvider(today).future);
  await ref.watch(recentSessionsProvider.future);
  final nights = await ref.watch(nightFeaturesProvider.future);
  final norms = await ref.watch(personalNormsProvider.future);
  final rhythm = computeRhythm(nights, asOfIso: dateIso(today));
  final inputs = await ref
      .watch(dayInputsRepositoryProvider)
      .forNights(
        [tomorrow],
        bedtimes: {tomorrow: usualBedtimeTonight(rhythm, today)},
      );
  return exposuresFor(inputs[tomorrow]!, norms);
});

/// Nights tagged unwell or travel: their own numbers still count, but they
/// are left out of what "normal" is.
Set<String> offNights(Map<String, Set<SleepTag>> tagged) => {
  for (final e in tagged.entries)
    if (e.value.contains(SleepTag.unwell) || e.value.contains(SleepTag.travel))
      e.key,
};

/// Everything the engine says about the night [nightIso], most important
/// first. The outlook is only there for the evening of the sleep day, from
/// mid-afternoon until the morning starts.
final sleepIntelligenceProvider =
    FutureProvider.family<SleepIntelligenceReport, String>((
      ref,
      nightIso,
    ) async {
      final now = ref.watch(clockProvider).now();
      final day = ref.watch(sleepDayProvider);
      final needHours = ref.watch(sleepTargetHoursProvider);
      final use24h = ref.watch(use24HourClockProvider);
      ref.watch(_sleepTagWritesProvider);
      final nights = await ref.watch(nightFeaturesProvider.future);
      final exposures = await ref.watch(dayExposuresProvider.future);
      final patterns = await ref.watch(personalPatternsProvider.future);
      final tags = ref
          .watch(sleepTagsRepositoryProvider)
          .allSince(dateIso(now.addDays(-sleepIntelligenceDays)));
      final exclude = offNights(tags);

      final night = nights.where((n) => n.dateIso == nightIso).firstOrNull;
      final deviations = night == null
          ? const <MetricDeviation>[]
          : deviationsFor(night, nights, excludeDates: exclude);
      final dayBefore = exposures[nightIso] ?? const <DayExposure>{};
      final previous = [
        for (final n in nights.reversed)
          if (n.dateIso.compareTo(nightIso) < 0) n,
      ].take(SleepIntelligenceParams.persistenceWindow - 1);
      final strain = assessStrain(
        tonight: deviations,
        previousNights: [
          for (final p in previous)
            deviationsFor(p, nights, excludeDates: exclude),
        ],
        dayBefore: dayBefore,
      );
      final hrv = computeHrvTrend(nights, asOfIso: nightIso);
      final rhythm = computeRhythm(nights, asOfIso: nightIso);
      final debt = computeSleepDebt(
        nights,
        needHours: needHours,
        asOfIso: nightIso,
      );

      TonightOutlook? outlook;
      if (nightIso == dateIso(day.date) && day.isEvening) {
        final records = await ref.watch(
          sleepHistoryProvider(wakePatternDays).future,
        );
        final tomorrow = day.date.addDays(1);
        final usualWake = wakeByWeekday(
          records,
        )[tomorrow.weekday - DateTime.monday].typical;
        outlook = buildTonightOutlook(
          exposuresToday: await ref.watch(tonightExposuresProvider.future),
          patterns: patterns,
          debt: debt,
          needHours: needHours,
          usualWakeTomorrow: usualWake == null
              ? null
              : DateTime(
                  tomorrow.year,
                  tomorrow.month,
                  tomorrow.day,
                  0,
                  usualWake % 1440,
                ),
          usualBedtime: usualBedtimeTonight(rhythm, day.date),
          use24h: use24h,
        );
      }

      return SleepIntelligenceReport(
        night: night,
        deviations: deviations,
        strain: strain,
        hrv: hrv,
        rhythm: rhythm,
        debt: debt,
        patterns: patterns,
        dayBefore: dayBefore,
        insights: composeInsights(
          night: night,
          deviations: deviations,
          strain: strain,
          hrv: hrv,
          rhythm: rhythm,
          debt: debt,
          patterns: patterns,
          dayBefore: dayBefore,
          needHours: needHours,
          use24h: use24h,
          // The trial belongs to today's page: an older night would show
          // where the trial stands now, not where it stood then.
          trial: nightIso == dateIso(day.date)
              ? await ref.watch(sleepTrialProgressProvider.future)
              : null,
        ),
        outlook: outlook,
      );
    });

// ── Trials ──────────────────────────────────────────────────────────────────

/// How long a finished trial's result stays on the page (heuristic).
const _trialResultShownDays = 14;

final sleepTrialRepositoryProvider = Provider<SleepTrialRepository>(
  (ref) => SleepTrialRepository(ref.watch(sharedPreferencesProvider)),
);

/// The one "try it for 10 nights" trial, or null.
class SleepTrialController extends Notifier<SleepTrial?> {
  @override
  SleepTrial? build() => ref.watch(sleepTrialRepositoryProvider).current();

  /// Starts a trial that skips [avoid] and watches [outcome], from the next
  /// night (the one after, when today already had the exposure). Null when
  /// the exposure is not something a person can skip, or a trial is still
  /// running.
  Future<SleepTrial?> start({
    required DayExposure avoid,
    required PatternOutcome outcome,
  }) async {
    if (!avoid.canAvoid) return null;
    if (state != null) {
      final progress = await ref.read(sleepTrialProgressProvider.future);
      if (progress?.result.status == TrialStatus.running) return null;
    }
    final now = ref.read(clockProvider).now();
    final today = ref.read(sleepDayProvider).date;
    final tonight = await ref.read(tonightExposuresProvider.future);
    // A stored trial may have changed while we waited.
    if (state != null) {
      final progress = await ref.read(sleepTrialProgressProvider.future);
      if (progress?.result.status == TrialStatus.running) return null;
    }
    final trial = SleepTrial(
      id: 'trial-${now.millisecondsSinceEpoch}',
      avoid: avoid,
      outcome: outcome,
      startIso: addIsoDays(dateIso(today), tonight.contains(avoid) ? 2 : 1),
    );
    await ref.read(sleepTrialRepositoryProvider).save(trial);
    state = trial;
    return trial;
  }
}

final sleepTrialProvider = NotifierProvider<SleepTrialController, SleepTrial?>(
  SleepTrialController.new,
);

/// The trial and where it stands today; null when there is none, or its
/// result has been on the page long enough.
final sleepTrialProgressProvider = FutureProvider<TrialProgress?>((ref) async {
  final trial = ref.watch(sleepTrialProvider);
  if (trial == null) return null;
  final today = dateIso(ref.watch(clockProvider).now());
  if (today.compareTo(addIsoDays(trial.endIso, _trialResultShownDays)) > 0) {
    return null;
  }
  final nights = await ref.watch(nightFeaturesProvider.future);
  final exposures = await ref.watch(dayExposuresProvider.future);
  return TrialProgress(
    trial: trial,
    result: evaluateTrial(trial, nights, exposures, asOfIso: today),
  );
});

// ── The score ──────────────────────────────────────────────────────────────

/// What the score needs to judge the night [nightIso] against the user's own
/// normal. It reads the nights, not the whole report, so a screen that only
/// wants the score does not wait for the pattern search.
final sleepScoreContextProvider =
    FutureProvider.family<SleepScoreContext, String>((ref, nightIso) async {
      final now = ref.watch(clockProvider).now();
      final needHours = ref.watch(sleepTargetHoursProvider);
      ref.watch(_sleepTagWritesProvider);
      final nights = await ref.watch(nightFeaturesProvider.future);
      final exclude = offNights(
        ref
            .watch(sleepTagsRepositoryProvider)
            .allSince(dateIso(now.addDays(-sleepIntelligenceDays))),
      );
      final night = nights.where((n) => n.dateIso == nightIso).firstOrNull;
      return SleepScoreContext(
        needHours: needHours,
        deviations: night == null
            ? const <MetricDeviation>[]
            : deviationsFor(night, nights, excludeDates: exclude),
        usualBedtimeMinute: computeRhythm(
          nights,
          asOfIso: nightIso,
        ).usualBedtimeMinute,
        deepBaseline: stageBaseline(
          nights,
          beforeIso: nightIso,
          minutesOf: (n) => n.deepMin,
          excludeDates: exclude,
        ),
        remBaseline: stageBaseline(
          nights,
          beforeIso: nightIso,
          minutesOf: (n) => n.remMin,
          excludeDates: exclude,
        ),
      );
    });

/// The score for [record] against the user's goal and their own normal. Null
/// while that normal is still being read, so the number never jumps from the
/// population formula to the personal one. If it cannot be read, the
/// population formula stands in.
final sleepScoreProvider = Provider.family<SleepRecoveryScore?, SleepRecord>((
  ref,
  record,
) {
  final need = ref.watch(sleepTargetHoursProvider);
  return ref
      .watch(sleepScoreContextProvider(record.dateIso))
      .when(
        data: (context) => SleepScoreEngine.calculate(
          record.copyWith(targetHours: need),
          context: context,
        ),
        loading: () => null,
        error: (_, _) =>
            SleepScoreEngine.calculate(record.copyWith(targetHours: need)),
      );
});

/// The score of today's night, once there is one.
final todaySleepScoreProvider = Provider<SleepRecoveryScore?>((ref) {
  final record = ref.watch(todaySleepProvider).valueOrNull;
  return record == null ? null : ref.watch(sleepScoreProvider(record));
});
