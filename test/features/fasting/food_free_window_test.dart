import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/fasting/domain/food_free_window.dart';

DateTime d7(int h, int m) => DateTime(2026, 12, 7, h, m);
DateTime d8(int h, int m) => DateTime(2026, 12, 8, h, m);

void main() {
  test('the founder example: 23 h 15 min without food in a 20 h fast', () {
    final w = computeFoodFreeWindow(
      fast: (start: d7(19, 0), end: d8(15, 0)),
      timedMeals: [d7(18, 45), d8(18, 0)],
      now: d8(20, 0),
    );

    expect(w.lastMealBefore, d7(18, 45));
    expect(w.firstMealAfter, d8(18, 0));
    expect(w.withoutFood, const Duration(hours: 23, minutes: 15));
    expect(w.isLowerBound, isFalse);
    expect(w.loggedFast, const Duration(hours: 20));
    expect(w.mealsDuringFast, 0);
  });

  test('no meal before the fast gives a lower bound from the fast start', () {
    final w = computeFoodFreeWindow(
      fast: (start: d7(19, 0), end: d8(15, 0)),
      timedMeals: [d8(18, 0)],
      now: d8(20, 0),
    );

    expect(w.lastMealBefore, isNull);
    expect(w.withoutFood, const Duration(hours: 23));
    expect(w.isLowerBound, isTrue);
  });

  test('a meal more than 24 h before the start is not the last meal', () {
    final w = computeFoodFreeWindow(
      fast: (start: d7(19, 0), end: d8(15, 0)),
      timedMeals: [DateTime(2026, 12, 6, 18, 59), d8(18, 0)],
      now: d8(20, 0),
    );

    expect(w.lastMealBefore, isNull);
    expect(w.isLowerBound, isTrue);
  });

  test('a meal inside the fast counts as eaten during the fast', () {
    final w = computeFoodFreeWindow(
      fast: (start: d7(19, 0), end: d8(15, 0)),
      timedMeals: [d7(18, 45), d8(9, 0), d8(18, 0)],
      now: d8(20, 0),
    );

    expect(w.mealsDuringFast, 1);
    // The first meal after the start is the one inside the fast.
    expect(w.firstMealAfter, d8(9, 0));
    expect(w.withoutFood, const Duration(hours: 14, minutes: 15));
  });

  test('an active fast with no meal after has no food-free length yet', () {
    final w = computeFoodFreeWindow(
      fast: (start: d7(19, 0), end: null),
      timedMeals: [d7(18, 45)],
      now: d8(10, 0),
    );

    expect(w.firstMealAfter, isNull);
    expect(w.withoutFood, isNull);
    expect(w.loggedFast, const Duration(hours: 15));
    expect(w.mealsDuringFast, 0);
  });

  test('a first meal more than 72 h after the start is not looked for', () {
    final w = computeFoodFreeWindow(
      fast: (start: d7(19, 0), end: DateTime(2026, 12, 11, 19)),
      timedMeals: [d7(18, 45), DateTime(2026, 12, 10, 19, 1)],
      now: DateTime(2026, 12, 12),
    );

    expect(w.firstMealAfter, isNull);
    expect(w.withoutFood, isNull);
  });

  test('no meals at all leaves every meal field empty', () {
    final w = computeFoodFreeWindow(
      fast: (start: d7(19, 0), end: d8(15, 0)),
      timedMeals: const [],
      now: d8(20, 0),
    );

    expect(w.lastMealBefore, isNull);
    expect(w.firstMealAfter, isNull);
    expect(w.withoutFood, isNull);
    expect(w.mealsDuringFast, 0);
    expect(w.loggedFast, const Duration(hours: 20));
  });

  group('firstMealInFast', () {
    test('is the earliest timed meal between start and end', () {
      final w = computeFoodFreeWindow(
        fast: (start: d7(19, 0), end: d8(15, 0)),
        timedMeals: [d7(18, 45), d8(11, 30), d8(8, 1), d8(18, 0)],
        now: d8(20, 0),
      );

      expect(w.mealsDuringFast, 2);
      expect(w.firstMealInFast, d8(8, 1));
    });

    test('is null when nothing was eaten during the fast', () {
      final w = computeFoodFreeWindow(
        fast: (start: d7(19, 0), end: d8(15, 0)),
        timedMeals: [d7(18, 45), d8(18, 0)],
        now: d8(20, 0),
      );

      expect(w.mealsDuringFast, 0);
      expect(w.firstMealInFast, isNull);
    });

    test('a meal at the very end is not inside the fast', () {
      final w = computeFoodFreeWindow(
        fast: (start: d7(19, 0), end: d8(15, 0)),
        timedMeals: [d8(15, 0)],
        now: d8(20, 0),
      );

      expect(w.firstMealInFast, isNull);
    });
  });
}
