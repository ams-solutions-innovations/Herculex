/// A fast as a span of time; [end] is null while it is still running.
typedef FastSpan = ({DateTime start, DateTime? end});

/// How far before a fast starts its last meal is looked for.
const Duration kLastMealLookBack = Duration(hours: 24);

/// How far after a fast starts its first meal is looked for.
const Duration kFirstMealLookAhead = Duration(hours: 72);

/// What the meal times say about one fast. Only meals with an eating time are
/// used: a meal's time is never guessed from when it was logged.
class FoodFreeWindow {
  const FoodFreeWindow({
    required this.lastMealBefore,
    required this.firstMealAfter,
    required this.withoutFood,
    required this.isLowerBound,
    required this.mealsDuringFast,
    required this.loggedFast,
    this.firstMealInFast,
  });

  /// The latest meal in the 24 h up to the start of the fast.
  final DateTime? lastMealBefore;

  /// The earliest meal after the start, within 72 h.
  final DateTime? firstMealAfter;

  /// From the last meal before the fast to the first one after it; null while
  /// there is no meal after.
  final Duration? withoutFood;

  /// [withoutFood] runs from the start of the fast, because no meal before it
  /// was logged, so the real stretch was at least that long.
  final bool isLowerBound;

  /// Meals with an eating time between the start and the end of the fast.
  final int mealsDuringFast;

  /// The fast as it was logged: start to end, or to now while it runs.
  final Duration loggedFast;

  /// The earliest meal with an eating time inside the fast, if any. Ending
  /// the fast there is what "I broke it at that meal" means.
  final DateTime? firstMealInFast;
}

/// Spec §8. [timedMeals] are eating times; the order does not matter.
FoodFreeWindow computeFoodFreeWindow({
  required FastSpan fast,
  required List<DateTime> timedMeals,
  required DateTime now,
}) {
  final start = fast.start;
  final end = fast.end ?? now;

  DateTime? lastBefore;
  DateTime? firstAfter;
  var during = 0;
  DateTime? firstInFast;
  for (final meal in timedMeals) {
    final inLookBack =
        !meal.isBefore(start.subtract(kLastMealLookBack)) &&
        !meal.isAfter(start);
    if (inLookBack && (lastBefore == null || meal.isAfter(lastBefore))) {
      lastBefore = meal;
    }
    if (meal.isAfter(start)) {
      if (!meal.isAfter(start.add(kFirstMealLookAhead)) &&
          (firstAfter == null || meal.isBefore(firstAfter))) {
        firstAfter = meal;
      }
      if (meal.isBefore(end)) {
        during++;
        if (firstInFast == null || meal.isBefore(firstInFast)) {
          firstInFast = meal;
        }
      }
    }
  }

  return FoodFreeWindow(
    lastMealBefore: lastBefore,
    firstMealAfter: firstAfter,
    withoutFood: firstAfter?.difference(lastBefore ?? start),
    isLowerBound: lastBefore == null,
    mealsDuringFast: during,
    loggedFast: end.difference(start),
    firstMealInFast: firstInFast,
  );
}
