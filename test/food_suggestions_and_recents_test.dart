import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/nutrition/data/nutrition_repository.dart';
import 'package:herculex/features/nutrition/data/openfoodfacts_client.dart';

import 'support/test_database.dart';

class _FixedClock implements Clock {
  DateTime fixed;
  _FixedClock(this.fixed);
  @override
  DateTime now() => fixed;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<int> insertFood(
    AppDatabase db, {
    required String name,
    double kcal = 100,
  }) {
    return db
        .into(db.foods)
        .insert(
          FoodsCompanion.insert(
            name: name,
            kcalPer100g: kcal,
            isCustom: const Value(true),
            source: const Value('local'),
          ),
        );
  }

  NutritionRepository repo(AppDatabase db, {Clock? clock}) =>
      NutritionRepository(
        db,
        OpenFoodFactsClient(),
        clock ?? const SystemClock(),
      );

  group('NutritionRepository.watchRecentlyLoggedFoods', () {
    test('returns unique foods ordered by latest loggedAt descending', () async {
      final db = await openTestDatabase();
      addTearDown(db.close);

      final clock = _FixedClock(DateTime(2026, 8, 21, 12, 0));
      final r = repo(db, clock: clock);

      final oatmealId = await insertFood(db, name: 'Oatmeal');
      final eggsId = await insertFood(db, name: 'Eggs');
      final bananaId = await insertFood(db, name: 'Banana');
      await insertFood(db, name: 'Protein Bar');

      // Log foods at different timestamps
      await r.logFood(
        date: DateTime(2026, 8, 20),
        foodId: oatmealId,
        grams: 50,
        loggedAt: DateTime(2026, 8, 20, 8, 0),
      );
      await r.logFood(
        date: DateTime(2026, 8, 20),
        foodId: bananaId,
        grams: 100,
        loggedAt: DateTime(2026, 8, 20, 10, 0),
      );
      await r.logFood(
        date: DateTime(2026, 8, 21),
        foodId: eggsId,
        grams: 120,
        loggedAt: DateTime(2026, 8, 21, 7, 30),
      );
      // Re-log oatmeal later (so oatmeal becomes the most recently logged)
      await r.logFood(
        date: DateTime(2026, 8, 21),
        foodId: oatmealId,
        grams: 60,
        loggedAt: DateTime(2026, 8, 21, 11, 0),
      );

      final recents = await r.watchRecentlyLoggedFoods().first;

      // Expected order: Oatmeal (21st 11:00) -> Eggs (21st 7:30) -> Banana (20th 10:00)
      // Protein Bar was never logged so it should not appear.
      expect(recents.map((f) => f.name).toList(), [
        'Oatmeal',
        'Eggs',
        'Banana',
      ]);
    });

    test('excludes soft-deleted foods from recents', () async {
      final db = await openTestDatabase();
      addTearDown(db.close);

      final clock = _FixedClock(DateTime(2026, 8, 21, 12, 0));
      final r = repo(db, clock: clock);

      final food1 = await insertFood(db, name: 'Food 1');
      final food2 = await insertFood(db, name: 'Food 2');

      await r.logFood(
        date: DateTime(2026, 8, 21),
        foodId: food1,
        grams: 100,
        loggedAt: DateTime(2026, 8, 21, 10, 0),
      );
      await r.logFood(
        date: DateTime(2026, 8, 21),
        foodId: food2,
        grams: 100,
        loggedAt: DateTime(2026, 8, 21, 9, 0),
      );

      await r.deleteFood(food1);

      final recents = await r.watchRecentlyLoggedFoods().first;
      expect(recents.map((f) => f.name).toList(), ['Food 2']);
    });
  });

  group('NutritionRepository.watchSuggestedFoods', () {
    test('suggests foods matching current hour and meal slot', () async {
      final db = await openTestDatabase();
      addTearDown(db.close);

      final now = DateTime(2026, 8, 21, 8, 15);
      final clock = _FixedClock(now);
      final r = repo(db, clock: clock);

      final breakfastFood = await insertFood(db, name: 'Oatmeal & Berries');
      final lunchFood = await insertFood(db, name: 'Chicken Rice Bowl');
      final dinnerFood = await insertFood(db, name: 'Salmon & Broccoli');

      // User logged breakfast food at 8:00 AM for breakfast over several days
      for (int i = 1; i <= 3; i++) {
        await r.logFood(
          date: DateTime(2026, 8, 21 - i),
          mealKey: 'breakfast',
          foodId: breakfastFood,
          grams: 80,
          loggedAt: DateTime(2026, 8, 21 - i, 8, 0),
        );
      }

      // User logged lunch food at 13:00 for lunch
      for (int i = 1; i <= 3; i++) {
        await r.logFood(
          date: DateTime(2026, 8, 21 - i),
          mealKey: 'lunch',
          foodId: lunchFood,
          grams: 200,
          loggedAt: DateTime(2026, 8, 21 - i, 13, 0),
        );
      }

      // User logged dinner food at 19:30 for dinner
      for (int i = 1; i <= 3; i++) {
        await r.logFood(
          date: DateTime(2026, 8, 21 - i),
          mealKey: 'dinner',
          foodId: dinnerFood,
          grams: 250,
          loggedAt: DateTime(2026, 8, 21 - i, 19, 30),
        );
      }

      // Query suggestions for 8:00 AM Breakfast
      final morningSuggestions = await r
          .watchSuggestedFoods(hour: 8, mealKey: 'breakfast')
          .first;

      expect(
        morningSuggestions.map((f) => f.name),
        contains('Oatmeal & Berries'),
      );
      expect(
        morningSuggestions.map((f) => f.name),
        isNot(contains('Chicken Rice Bowl')),
      );
      expect(
        morningSuggestions.map((f) => f.name),
        isNot(contains('Salmon & Broccoli')),
      );

      // Query suggestions for 13:00 Lunch
      final lunchSuggestions = await r
          .watchSuggestedFoods(hour: 13, mealKey: 'lunch')
          .first;

      expect(
        lunchSuggestions.map((f) => f.name),
        contains('Chicken Rice Bowl'),
      );
      expect(
        lunchSuggestions.map((f) => f.name),
        isNot(contains('Oatmeal & Berries')),
      );
      expect(
        lunchSuggestions.map((f) => f.name),
        isNot(contains('Salmon & Broccoli')),
      );
    });

    test('excludes soft-deleted foods from suggestions', () async {
      final db = await openTestDatabase();
      addTearDown(db.close);

      final now = DateTime(2026, 8, 21, 8, 0);
      final clock = _FixedClock(now);
      final r = repo(db, clock: clock);

      final food = await insertFood(db, name: 'Deleted Breakfast Food');
      await r.logFood(
        date: DateTime(2026, 8, 20),
        mealKey: 'breakfast',
        foodId: food,
        grams: 100,
        loggedAt: DateTime(2026, 8, 20, 8, 0),
      );

      await r.deleteFood(food);

      final suggestions = await r
          .watchSuggestedFoods(hour: 8, mealKey: 'breakfast')
          .first;

      expect(
        suggestions.map((f) => f.name),
        isNot(contains('Deleted Breakfast Food')),
      );
    });
  });

  group('one food saved under several rows', () {
    late AppDatabase db;
    late NutritionRepository r;
    final now = DateTime(2026, 8, 21, 16);

    setUp(() async {
      db = await openTestDatabase();
      r = repo(db, clock: _FixedClock(now));
    });
    tearDown(() => db.close());

    Future<int> drink(String name, String brand, {double carbs = 0.9}) => db
        .into(db.foods)
        .insert(
          FoodsCompanion.insert(
            name: name,
            brand: Value(brand),
            kcalPer100g: 2,
            carbsPer100g: Value(carbs),
            isCustom: const Value(true),
            source: const Value('local'),
          ),
        );

    Future<void> log(int foodId, int daysAgo) => r.logFood(
      date: DateTime(2026, 8, 21 - daysAgo),
      mealKey: 'snack',
      foodId: foodId,
      grams: 500,
      loggedAt: DateTime(2026, 8, 21 - daysAgo, 16),
    );

    test('is suggested and listed once, the one used most', () async {
      final white = await drink('Monster Energy Ultra (White)', 'Rambler AI');
      final again = await drink(
        'Monster Energy Ultra White',
        'Rambler AI',
        carbs: 1,
      );
      final labelled = await drink(
        'Ultra White energijska pijača',
        'Monster Energy',
      );
      final strawberry = await drink(
        'Monster Energy Ultra Strawberry Dreams',
        'Rambler AI',
        carbs: 0.8,
      );
      for (final day in [1, 2, 3]) {
        await log(labelled, day);
      }
      await log(white, 4);
      await log(again, 5);
      await log(strawberry, 6);

      final suggested = await r
          .watchSuggestedFoods(hour: 16, mealKey: 'snack')
          .first;
      expect(suggested.map((f) => f.id), [labelled, strawberry]);

      final recent = await r.watchRecentlyLoggedFoods().first;
      expect(recent.map((f) => f.id), [labelled, strawberry]);
    });

    test('copies do not take the places of other foods', () async {
      for (var i = 0; i < 4; i++) {
        await log(await drink('Ultra White', 'Monster'), 1);
      }
      final eggs = await insertFood(db, name: 'Eggs');
      await log(eggs, 20);

      final suggested = await r
          .watchSuggestedFoods(hour: 16, mealKey: 'snack', limit: 2)
          .first;
      expect(suggested.map((f) => f.name), ['Ultra White', 'Eggs']);
      final recent = await r.watchRecentlyLoggedFoods(limit: 2).first;
      expect(recent.map((f) => f.name), ['Ultra White', 'Eggs']);
    });

    test('the same name with other values stays', () async {
      final light = await insertFood(db, name: 'Yoghurt', kcal: 45);
      final full = await insertFood(db, name: 'Yoghurt', kcal: 95);
      await log(light, 1);
      await log(full, 2);

      final recent = await r.watchRecentlyLoggedFoods().first;
      expect(recent.map((f) => f.id), [light, full]);
    });
  });

  group('NutritionRepository.frequentlyPairedFoods', () {
    test(
      'learns foods added alongside a selected food in the same meal',
      () async {
        final db = await openTestDatabase();
        addTearDown(db.close);
        final r = repo(db);
        final chicken = await insertFood(db, name: 'Chicken');
        final rice = await insertFood(db, name: 'Rice');
        final broccoli = await insertFood(db, name: 'Broccoli');

        for (final day in [1, 2, 3]) {
          final date = DateTime(2026, 8, day);
          await r.logFood(
            date: date,
            mealKey: 'lunch',
            foodId: chicken,
            grams: 200,
          );
          await r.logFood(
            date: date,
            mealKey: 'lunch',
            foodId: rice,
            grams: 150,
          );
        }
        await r.logFood(
          date: DateTime(2026, 8, 3),
          mealKey: 'lunch',
          foodId: broccoli,
          grams: 100,
        );

        final paired = await r.frequentlyPairedFoods(chicken, mealKey: 'lunch');
        expect(paired.map((food) => food.name), ['Rice', 'Broccoli']);
      },
    );
  });
}
