import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/features/fasting/application/fasting_providers.dart';
import 'package:herculex/features/measurements/domain/weigh_in_context.dart';
import 'package:herculex/features/nutrition/application/nutrition_providers.dart';
import 'package:intl/intl.dart';

/// `dateIso` → stored path of that day's scale photo.
final scalePhotoPathsProvider = StreamProvider<Map<String, String>>((ref) {
  return ref.watch(measurementsRepositoryProvider).watchScalePhotoPaths();
});

/// How far back a fast that is still running at a weigh-in may have started.
const _fastLookBackDays = 7;

/// The state one weigh-in was taken in, from the fasts and the meals that
/// have an eating time.
final weighInContextProvider = FutureProvider.autoDispose
    .family<WeighInContext, DateTime>((ref, measuredAt) async {
      final nutrition = ref.read(nutritionRepositoryProvider);
      final day = DateFormat('yyyy-MM-dd');
      final meals = await nutrition.timedEntriesBetween(
        measuredAt.subtract(kWeighInMealLookBack),
        measuredAt.add(const Duration(seconds: 1)),
      );
      final untimed = await nutrition.datesWithUntimedEntries({
        day.format(measuredAt),
        day.format(measuredAt.addDays(-1)),
      });
      final sessions = await ref
          .read(fastingRepositoryProvider)
          .sessionsStartedSince(measuredAt.addDays(-_fastLookBackDays));
      return assessWeighIn(
        measuredAt: measuredAt,
        timedMeals: [for (final m in meals) ?m.eatenAt],
        hasUntimedFoodNearby: untimed.isNotEmpty,
        fasts: [for (final s in sessions) (start: s.startedAt, end: s.endedAt)],
        now: ref.read(clockProvider).now(),
      );
    });
