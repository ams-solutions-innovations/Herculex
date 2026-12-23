import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/nutrition/data/nutrition_repository.dart';
import 'package:herculex/features/nutrition/data/openfoodfacts_client.dart';
import 'package:herculex/features/nutrition/presentation/sheets/log_entry_sheet.dart';
import 'package:herculex/features/nutrition/presentation/views/recipe_builder_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
import '../../support/test_database.dart';

void main() {
  late AppDatabase db;
  late NutritionRepository repo;
  final clock = FakeClock(DateTime(2026, 12, 22, 18));
  final day = DateTime(2026, 12, 22);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = await openTestDatabase();
    clock.set(DateTime(2026, 12, 22, 18));
    repo = NutritionRepository(db, OpenFoodFactsClient(), clock);
  });

  tearDown(() => db.close());

  Future<RecipeData> seedRecipe({
    String name = 'Protein Oats',
    int servings = 2,
  }) async {
    final food = await repo.createCustomFood(
      name: 'Oats',
      kcalPer100g: 380,
      proteinPer100g: 13,
      carbsPer100g: 66,
      fatPer100g: 7,
    );
    final recipeId = await repo.createRecipe(name: name, servings: servings);
    await repo.addIngredient(recipeId: recipeId, foodId: food.id, grams: 100);
    return (await repo.recipeById(recipeId))!;
  }

  Future<void> pumpAndOpen(
    WidgetTester tester,
    Future<bool?> Function(BuildContext context) open,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          sharedPreferencesProvider.overrideWithValue(prefs),
          clockProvider.overrideWithValue(clock),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => open(context),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<void> flushTimers(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 1));
  }

  testWidgets('Log Recipe 3-dot menu shows recipe options', (tester) async {
    final recipe = await seedRecipe();
    await pumpAndOpen(
      tester,
      (context) => LogEntrySheet.forRecipe(
        context,
        recipe: recipe,
        date: day,
        initialMealKey: 'breakfast',
      ),
    );

    expect(find.text('Log Recipe'), findsOneWidget);
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();

    expect(find.text('Edit servings'), findsOneWidget);
    expect(find.text('Edit recipe'), findsOneWidget);
    expect(find.text('Add ingredients (AI)'), findsOneWidget);
    expect(find.text('Delete recipe'), findsOneWidget);
    expect(find.text('Delete log'), findsNothing);

    await flushTimers(tester);
  });

  testWidgets('Edit recipe opens RecipeBuilderView', (tester) async {
    final recipe = await seedRecipe();
    await pumpAndOpen(
      tester,
      (context) => LogEntrySheet.forRecipe(
        context,
        recipe: recipe,
        date: day,
        initialMealKey: 'breakfast',
      ),
    );

    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit recipe'));
    await tester.pumpAndSettle();

    expect(find.byType(RecipeBuilderView), findsOneWidget);
    expect(find.text('Edit Recipe'), findsOneWidget);

    await flushTimers(tester);
  });

  testWidgets('Delete recipe confirms, soft-deletes, and closes Log Recipe', (
    tester,
  ) async {
    final recipe = await seedRecipe(name: 'Overnight Oats');
    await pumpAndOpen(
      tester,
      (context) => LogEntrySheet.forRecipe(
        context,
        recipe: recipe,
        date: day,
        initialMealKey: 'breakfast',
      ),
    );

    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete recipe'));
    await tester.pumpAndSettle();

    expect(find.text('Delete "Overnight Oats"?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();

    final reloaded = await repo.recipeById(recipe.id);
    expect(reloaded?.deletedAt, isNotNull);
    expect(find.text('Log Recipe'), findsNothing);
    expect(find.text('open'), findsOneWidget);

    await flushTimers(tester);
  });

  testWidgets(
    'Editing a logged recipe keeps Delete log after soft-deleting the recipe',
    (tester) async {
      final recipe = await seedRecipe(name: 'Pancakes');
      await repo.logRecipe(
        date: day,
        mealKey: 'breakfast',
        recipeId: recipe.id,
        servings: 1,
      );
      final entry = (await db.select(db.foodEntries).get()).single;

      await pumpAndOpen(
        tester,
        (context) => LogEntrySheet.forEntry(
          context,
          entry: entry,
          recipe: recipe,
          date: day,
        ),
      );

      await tester.tap(find.byTooltip('More options'));
      await tester.pumpAndSettle();
      expect(find.text('Edit recipe'), findsOneWidget);
      expect(find.text('Delete recipe'), findsOneWidget);
      expect(find.text('Delete log'), findsOneWidget);

      await tester.tap(find.text('Delete recipe'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();

      expect((await repo.recipeById(recipe.id))?.deletedAt, isNotNull);
      expect(await db.select(db.foodEntries).get(), hasLength(1));

      await tester.tap(find.byTooltip('More options'));
      await tester.pumpAndSettle();
      expect(find.text('Edit recipe'), findsNothing);
      expect(find.text('Delete recipe'), findsNothing);
      expect(find.text('Delete log'), findsOneWidget);

      await flushTimers(tester);
    },
  );

  test('refreshEntrySnapshotFromRecipe updates snapshot name and macros', () async {
    final recipe = await seedRecipe(name: 'Old Name', servings: 2);
    await repo.logRecipe(
      date: day,
      mealKey: 'breakfast',
      recipeId: recipe.id,
      servings: 1,
    );
    final entry = (await repo.watchEntriesForDate(day).first).single;
    expect(entry.snapshotName, 'Old Name');
    expect(entry.snapshotKcal, closeTo(190, 0.1));

    await repo.updateRecipe(id: recipe.id, name: 'New Name', servings: 1);
    await repo.refreshEntrySnapshotFromRecipe(entry.id, recipe.id);

    final updated = (await repo.watchEntriesForDate(day).first).single;
    expect(updated.snapshotName, 'New Name');
    expect(updated.snapshotKcal, closeTo(380, 0.1));
  });
}
