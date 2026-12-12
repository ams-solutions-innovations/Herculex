import 'package:herculex/features/fasting/domain/food_free_window.dart';

/// A weigh-in this many hours after the last meal counts as fasted: an
/// overnight fast (heuristic).
const double kFastedWeighInMinHours = 8;

/// How far before a weigh-in a meal is looked for.
const Duration kWeighInMealLookBack = Duration(hours: 24);

const Duration _fastedAfter = Duration(
  minutes: (kFastedWeighInMinHours * 60) ~/ 1,
);

enum WeighInState { fasted, fed, unknown }

/// What the fasts and meal times say about the state a weigh-in was taken in.
class WeighInContext {
  const WeighInContext({
    required this.state,
    this.intoFast,
    this.sinceLastMeal,
  });

  const WeighInContext.unknown() : this(state: WeighInState.unknown);

  final WeighInState state;

  /// How long into a fast, when the weigh-in was inside one.
  final Duration? intoFast;

  /// How long after the last timed meal, when there is one in the 24 h before.
  final Duration? sinceLastMeal;
}

/// Reads one weigh-in against the fasts and the meals that have an eating time.
/// [hasUntimedFoodNearby]: food was logged without a time on the weigh-in's day
/// or the day before, so a long gap since the last timed meal proves nothing.
///
/// In order: inside a fast is fasted; a timed meal under 8 h before is fed; a
/// timed meal 8 h or more before, with no untimed food nearby, is fasted;
/// anything else is unknown.
WeighInContext assessWeighIn({
  required DateTime measuredAt,
  required List<DateTime> timedMeals,
  required bool hasUntimedFoodNearby,
  required List<FastSpan> fasts,
  required DateTime now,
}) {
  for (final fast in fasts) {
    final end = fast.end ?? now;
    if (!measuredAt.isBefore(fast.start) && measuredAt.isBefore(end)) {
      return WeighInContext(
        state: WeighInState.fasted,
        intoFast: measuredAt.difference(fast.start),
      );
    }
  }

  DateTime? last;
  for (final meal in timedMeals) {
    if (meal.isAfter(measuredAt)) continue;
    if (meal.isBefore(measuredAt.subtract(kWeighInMealLookBack))) continue;
    if (last == null || meal.isAfter(last)) last = meal;
  }
  if (last == null) return const WeighInContext.unknown();

  final since = measuredAt.difference(last);
  if (since < _fastedAfter) {
    return WeighInContext(state: WeighInState.fed, sinceLastMeal: since);
  }
  if (!hasUntimedFoodNearby) {
    return WeighInContext(state: WeighInState.fasted, sinceLastMeal: since);
  }
  return const WeighInContext.unknown();
}
