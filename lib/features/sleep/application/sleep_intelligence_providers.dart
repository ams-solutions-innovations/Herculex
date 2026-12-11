// Riverpod providers feeding the sleep-intelligence engine: the nights with
// their vitals, the day before each night, and the patterns found in them.

import 'dart:async';

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/features/fasting/application/fasting_providers.dart';
import 'package:herculex/features/health/application/cycle_providers.dart';
import 'package:herculex/features/nutrition/application/nutrition_providers.dart';
import 'package:herculex/features/nutrition/domain/meal.dart' show dateIso;
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/sleep/data/day_inputs_repository.dart';
import 'package:herculex/features/sleep/data/night_biometrics_store.dart';
import 'package:herculex/features/sleep/domain/intelligence/day_exposure.dart';
import 'package:herculex/features/sleep/domain/intelligence/night_features.dart';
import 'package:herculex/features/sleep/domain/intelligence/personal_patterns.dart';

/// How many days back the engine reads: a half year, the same as the wake
/// pattern.
const sleepIntelligenceDays = 180;

final nightBiometricsStoreProvider = Provider<NightBiometricsStore>(
  (ref) => NightBiometricsStore(ref.watch(appDatabaseProvider)),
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

/// What happened in the day before each night, by the night's `dateIso`.
/// Recomputed when a night is written and when a tag changes.
final dayExposuresProvider = FutureProvider<Map<String, Set<DayExposure>>>((
  ref,
) async {
  // Only the change matters: the repository reads the tags itself.
  ref.watch(_sleepTagWritesProvider);
  final nights = await ref.watch(nightFeaturesProvider.future);
  final inputs = await ref
      .watch(dayInputsRepositoryProvider)
      .forNights(
        [for (final n in nights) n.dateIso],
        bedtimes: {for (final n in nights) n.dateIso: n.bedtime},
      );
  final norms = personalNorms(inputs.values.toList());
  return {for (final e in inputs.entries) e.key: exposuresFor(e.value, norms)};
});

/// The user's own patterns, strongest first as the engine returns them. The
/// permutation tests run off the main thread.
final personalPatternsProvider = FutureProvider<List<PersonalPattern>>((
  ref,
) async {
  final nights = await ref.watch(nightFeaturesProvider.future);
  final exposures = await ref.watch(dayExposuresProvider.future);
  final job = _PatternJob(
    nights: nights,
    exposures: exposures,
    asOfIso: dateIso(ref.watch(clockProvider).now()),
  );
  return compute(_findPatterns, job);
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
