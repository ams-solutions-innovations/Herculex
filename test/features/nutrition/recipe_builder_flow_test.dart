import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/nutrition/data/nutrition_repository.dart';
import 'package:herculex/features/nutrition/data/openfoodfacts_client.dart';
import 'package:herculex/features/nutrition/presentation/dialogs/rambler_recipe_dialog.dart';
import 'package:herculex/features/nutrition/presentation/sheets/food_picker_sheet.dart';
import 'package:herculex/features/nutrition/presentation/views/recipe_builder_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
import '../../support/test_database.dart';

void main() {
  group('Recipe Builder Flow', () {
    test('RecipeBuilderView instantiates correctly', () {
      const view = RecipeBuilderView();
      expect(view.isMeal, isFalse);
      expect(view.existingRecipe, isNull);
    });

    test('FoodPickerSheet.showForRecipe can be configured', () {
      const sheet = FoodPickerSheet(recipeId: 42, mealKey: 'recipe');
      expect(sheet.recipeId, equals(42));
      expect(sheet.mealKey, equals('recipe'));
    });

    test('RamblerRecipeDialog can be configured with recipe parameters', () {
      const dialog = RamblerRecipeDialog(
        existingRecipeId: 10,
        initialRecipeName: 'Protein Shake',
        initialServings: 2,
      );
      expect(dialog.existingRecipeId, equals(10));
      expect(dialog.initialRecipeName, equals('Protein Shake'));
      expect(dialog.initialServings, equals(2));
    });
  });

  group('RecipeBuilderView layout', () {
    late AppDatabase db;
    late NutritionRepository repo;
    final clock = FakeClock(DateTime(2026, 12, 22, 18));

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      db = await openTestDatabase();
      repo = NutritionRepository(db, OpenFoodFactsClient(), clock);
    });

    tearDown(() => db.close());

    Future<void> pumpView(
      WidgetTester tester, {
      RecipeData? existingRecipe,
      Size size = const Size(360, 780),
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final prefs = await SharedPreferences.getInstance();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            sharedPreferencesProvider.overrideWithValue(prefs),
            clockProvider.overrideWithValue(clock),
          ],
          child: MaterialApp(
            home: RecipeBuilderView(existingRecipe: existingRecipe),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('empty state has no overflow on narrow phone and no duplicates',
        (tester) async {
      await pumpView(tester);

      expect(find.text('Share with'), findsNothing);
      expect(find.text('Add Food'), findsOneWidget);
      expect(find.text('Rambler AI'), findsOneWidget);
      expect(find.text('Scan Code'), findsOneWidget);
      expect(find.text('per serving'), findsOneWidget);
      expect(find.byTooltip('Delete recipe'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(minutes: 1));
    });

    testWidgets('populated state renders cleanly on narrow phone with delete',
        (tester) async {
      final food = await repo.createCustomFood(
        name: 'Greek Yogurt High Protein Plain',
        kcalPer100g: 97,
        proteinPer100g: 10,
        carbsPer100g: 4,
        fatPer100g: 5,
      );
      final id = await repo.createRecipe(name: 'Breakfast Bowl', servings: 2);
      await repo.addIngredient(recipeId: id, foodId: food.id, grams: 250);
      final recipe = (await repo.recipeById(id))!;

      await pumpView(tester, existingRecipe: recipe);

      expect(find.text('Ingredients'), findsOneWidget);
      expect(find.text('1'), findsWidgets);
      expect(find.text('Greek Yogurt High Protein Plain'), findsOneWidget);
      expect(find.text('Add'), findsOneWidget);
      expect(find.text('Scan'), findsOneWidget);
      expect(find.text('Rambler'), findsOneWidget);
      expect(find.byTooltip('Delete recipe'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(minutes: 1));
    });
  });
}
