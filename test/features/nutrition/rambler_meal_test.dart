import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/nutrition/data/nutrition_repository.dart';
import 'package:herculex/features/nutrition/data/openfoodfacts_client.dart';
import 'package:herculex/features/nutrition/presentation/dialogs/rambler_food_dialog.dart';
import 'package:herculex/services/ai/ai_backends.dart';
import 'package:herculex/services/ai/gemini_backend.dart';
import 'package:herculex/services/ai/gemini_backend_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
import '../../support/test_database.dart';

class _FakeBackend implements GeminiBackend, RamblerMealBackend {
  String? text;
  int photos = -1;
  List<({String key, String label})> slots = const [];

  @override
  Future<Map<String, dynamic>> analyzeRamblerMeal({
    required String text,
    required List<AiPhoto> photos,
    required List<({String key, String label})> mealSlots,
    String? preferredMealKey,
  }) async {
    this.text = text;
    this.photos = photos.length;
    slots = mealSlots;
    Map<String, dynamic> item(String meal, String name, double grams) => {
      'mealKey': meal,
      'name': name,
      'servingGrams': grams,
      'portionAmount': grams,
      'portionUnit': 'g',
      'kcalPer100g': 500,
      'proteinPer100g': 1,
      'carbsPer100g': 1,
      'fatPer100g': 1,
    };
    return {
      'items': [item('breakfast', 'Skyr', 200), item('dinner', 'Golaz', 300)],
    };
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late AppDatabase db;
  late NutritionRepository repo;
  final clock = FakeClock(DateTime(2026, 12, 22, 19));
  final day = DateTime(2026, 12, 22);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = await openTestDatabase();
    repo = NutritionRepository(db, OpenFoodFactsClient(), clock);
  });

  tearDown(() => db.close());

  Future<FoodData> food(String name, {String? brand, double kcal = 60}) =>
      repo.createCustomFood(
        name: name,
        brand: brand,
        kcalPer100g: kcal,
        proteinPer100g: 11,
        carbsPer100g: 4,
        fatPer100g: 0,
      );

  Future<void> logged(FoodData f) => repo.logFood(
    date: day.subtract(const Duration(days: 3)),
    mealKey: 'lunch',
    foodId: f.id,
    portionAmount: 100,
    portionUnit: 'g',
  );

  group('matching a spoken food to the database', () {
    test('takes the food with the same name, brand aside', () async {
      final skyr = await food('Skyr', brand: 'Alpro');
      await food('Skyr juha');
      expect((await repo.matchFoodByName('skyr'))?.id, skyr.id);
    });

    test('takes a longer name only when it was logged before', () async {
      final vanilla = await food('Skyr vanilija');
      expect(await repo.matchFoodByName('skyr'), isNull);
      await logged(vanilla);
      expect((await repo.matchFoodByName('skyr'))?.id, vanilla.id);
    });

    test('reads plural endings and capital letters with carets', () async {
      final eggs = await food('Jajce');
      final pasta = await food('Špageti bolognese');
      expect((await repo.matchFoodByName('jajca'))?.id, eggs.id);
      expect((await repo.matchFoodByName('špageti bolognese'))?.id, pasta.id);
    });

    test('never matches an earlier AI estimate or an unrelated food', () async {
      await food('Golaz', brand: 'Rambler AI');
      await food('Piščančja juha');
      expect(await repo.matchFoodByName('golaz'), isNull);
      expect(await repo.matchFoodByName('piščančje prsi'), isNull);
    });
  });

  testWidgets('no meal chip is cut off at the edge of a phone', (tester) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          sharedPreferencesProvider.overrideWithValue(prefs),
          clockProvider.overrideWithValue(clock),
          geminiBackendProvider.overrideWithValue(_FakeBackend()),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => RamblerFoodDialog.show(
                  context,
                  date: day,
                  initialMealKey: 'lunch',
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    final chips = find.byType(ChoiceChip);
    expect(chips, findsAtLeastNWidgets(3));
    for (var i = 0; i < chips.evaluate().length; i++) {
      final rect = tester.getRect(chips.at(i));
      expect(rect.left, greaterThanOrEqualTo(20), reason: 'chip $i');
      expect(rect.right, lessThanOrEqualTo(402 - 20), reason: 'chip $i');
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('photo and words become foods in the meals that were named', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final skyr = await food('Skyr');
    final dir = Directory.systemTemp.createTempSync('rambler');
    addTearDown(() => dir.deleteSync(recursive: true));
    final photo = File('${dir.path}/meal.jpg')..writeAsBytesSync([1, 2, 3]);
    final backend = _FakeBackend();
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          sharedPreferencesProvider.overrideWithValue(prefs),
          clockProvider.overrideWithValue(clock),
          geminiBackendProvider.overrideWithValue(backend),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => RamblerFoodDialog.show(
                  context,
                  date: day,
                  initialMealKey: 'lunch',
                  initialPhotos: [photo],
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await tester.tap(find.text('open'));
    await settle();

    // A photo is enough: nothing has to be typed. Reading the file is real IO.
    await tester.runAsync(() async {
      await tester.tap(find.text('Analyze with Herculex AI'));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await settle();

    expect(backend.photos, 1);
    expect(backend.slots.map((s) => s.key), contains('breakfast'));
    expect(find.textContaining('From your database'), findsOneWidget);
    expect(find.text('Breakfast'), findsWidgets);
    expect(find.text('Dinner'), findsWidgets);

    await tester.tap(find.text('Log to diary (2)'));
    await settle();

    final entries = await db.select(db.foodEntries).get();
    final breakfast = entries.singleWhere((e) => e.meal == 'breakfast');
    expect(breakfast.foodId, skyr.id);
    expect(breakfast.snapshotKcal, 60);
    expect(breakfast.portionAmount, 200);
    final dinner = entries.singleWhere((e) => e.meal == 'dinner');
    expect(dinner.snapshotKcal, 500);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 1));
  });
}
