// Providers only the Sleep page reads: the night's stages, what its stage
// lengths are compared with, the usual score and the card order.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/features/health/application/health_providers.dart';
import 'package:herculex/features/health/data/health_service.dart';
import 'package:herculex/features/health/domain/sleep_night_detail.dart';
import 'package:herculex/features/nutrition/domain/meal.dart' show dateIso;
import 'package:herculex/features/sleep/application/sleep_intelligence_providers.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/sleep/data/sleep_intro_store.dart';
import 'package:herculex/features/sleep/data/sleep_layout_repository.dart';
import 'package:herculex/features/sleep/domain/intelligence/night_features.dart';
import 'package:herculex/features/sleep/domain/intelligence/robust_stats.dart';
import 'package:herculex/features/sleep/domain/intelligence/stage_baseline.dart';
import 'package:herculex/features/sleep/domain/night_heart_series.dart';
import 'package:herculex/features/sleep/domain/night_scrub.dart';
import 'package:herculex/features/sleep/domain/sleep_card_layout.dart';

/// How much history the page reads: everything, for the long-term chart's
/// "All" range.
const sleepTrendHistoryDays = 3650;

/// The recorded stages of the night filed under a `dateIso`, live.
final sleepSegmentsForNightProvider =
    StreamProvider.family<List<SleepSegment>, String>(
      (ref, night) => ref.watch(sleepRepositoryProvider).watchSegments(night),
    );

/// The user's usual minutes of each stage before one night; a field is null
/// while there are too few nights.
typedef StageUsuals = ({
  RobustBaseline? deep,
  RobustBaseline? rem,
  RobustBaseline? light,
  RobustBaseline? awake,
});

final sleepStageUsualsProvider = FutureProvider.family<StageUsuals, String>((
  ref,
  nightIso,
) async {
  final now = ref.watch(clockProvider).now();
  final nights = await ref.watch(nightFeaturesProvider.future);
  final exclude = offNights(
    ref
        .watch(sleepTagsRepositoryProvider)
        .allSince(dateIso(now.addDays(-sleepIntelligenceDays))),
  );
  RobustBaseline? of(double? Function(NightFeatures n) minutes) =>
      stageBaseline(
        nights,
        beforeIso: nightIso,
        minutesOf: minutes,
        excludeDates: exclude,
      );
  return (
    deep: of((n) => n.deepMin),
    rem: of((n) => n.remMin),
    light: of((n) => n.lightMin),
    awake: of((n) => n.awakeMin),
  );
});

/// How many earlier nights the usual score is the middle of, and the fewest
/// that make one.
const _scoreNights = 14;
const _minScoreNights = 5;

/// The middle score of the nights before one night, or null with too few.
final usualSleepScoreProvider = Provider.family<int?, String>((ref, nightIso) {
  final history =
      ref.watch(sleepHistoryProvider(wakePatternDays)).valueOrNull ?? const [];
  final scores = <int>[
    for (final r
        in history
            .where((r) => r.dateIso.compareTo(nightIso) < 0)
            .take(_scoreNights))
      if (ref.watch(sleepScoreProvider(r)) case final score?) score.score,
  ]..sort();
  return scores.length < _minScoreNights ? null : scores[scores.length ~/ 2];
});

final sleepLayoutRepositoryProvider = Provider<SleepLayoutRepository>(
  (ref) => SleepLayoutRepository(ref.watch(sharedPreferencesProvider)),
);

/// The order of the Sleep page's cards, saved on every change.
class SleepLayoutController extends Notifier<SleepCardLayout> {
  @override
  SleepCardLayout build() => ref.watch(sleepLayoutRepositoryProvider).load();

  void reorder(SleepCardGroup group, int oldIndex, int newIndex) =>
      _save(state.reorder(group, oldIndex, newIndex));

  void toggle(SleepCard card) => _save(state.toggle(card));

  void reset() => _save(SleepCardLayout.defaults);

  void _save(SleepCardLayout layout) {
    state = layout;
    ref.read(sleepLayoutRepositoryProvider).save(layout);
  }
}

final sleepLayoutProvider =
    NotifierProvider<SleepLayoutController, SleepCardLayout>(
      SleepLayoutController.new,
    );

/// Whether the ring has drawn the night today.
final sleepIntroStoreProvider = Provider<SleepIntroStore>(
  (ref) => SleepIntroStore(ref.watch(sharedPreferencesProvider)),
);

/// What the user is pointing at on the night, shared by the ring, the timeline
/// and the stage tiles. Null when nothing is.
final sleepNightFocusProvider = StateProvider.autoDispose<NightFocus?>(
  (ref) => null,
);

/// A night's heart rate, read from the health store on demand: the app keeps
/// only the night's summary. The page asks when the timeline is first touched.
final nightHeartRateProvider = FutureProvider.autoDispose
    .family<NightHeartSeries, ({DateTime from, DateTime to})>((
      ref,
      night,
    ) async {
      final samples = await ref
          .watch(healthServiceProvider)
          .readNightHeartRate(night.from, night.to);
      return NightHeartSeries.from(samples, from: night.from, to: night.to);
    });
