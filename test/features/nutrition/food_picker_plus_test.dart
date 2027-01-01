import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/components/premium_button.dart';
import 'package:herculex/features/nutrition/data/nutrition_repository.dart';
import 'package:herculex/features/nutrition/data/openfoodfacts_client.dart';
import 'package:herculex/features/nutrition/domain/meal.dart';
import 'package:herculex/features/nutrition/presentation/sheets/food_picker_sheet.dart';
import 'package:herculex/features/nutrition/presentation/sheets/log_entry_sheet.dart';
import 'package:herculex/features/nutrition/presentation/sheets/quick_add_sheet.dart';
import 'package:herculex/features/nutrition/presentation/sheets/serving_size_picker_sheet.dart';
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

  Future<void> pumpAndOpen(
    WidgetTester tester,
    void Function(BuildContext context) open,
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

  Future<List<FoodEntryData>> entriesOn(DateTime date) => (db.select(
    db.foodEntries,
  )..where((e) => e.dateIso.equals(dateIso(date)))).get();

  Future<FoodData> seedRecentFood() async {
    final food = await repo.createCustomFood(
      name: 'Skyr',
      kcalPer100g: 60,
      proteinPer100g: 11,
      carbsPer100g: 4,
      fatPer100g: 0,
    );
    await repo.logFood(
      date: day.subtract(const Duration(days: 1)),
      mealKey: 'breakfast',
      foodId: food.id,
      portionAmount: 100,
      portionUnit: 'g',
    );
    return food;
  }

  testWidgets('plus on a recent food asks for the amount before logging it', (
    tester,
  ) async {
    await seedRecentFood();
    await pumpAndOpen(
      tester,
      (context) =>
          FoodPickerSheet.show(context, date: day, mealKey: 'breakfast'),
    );

    await tester.tap(find.byIcon(Icons.add_rounded).first);
    await tester.pumpAndSettle();

    expect(find.byType(ServingSizePickerSheet), findsOneWidget);
    expect(await entriesOn(day), isEmpty);

    final field = find.descendant(
      of: find.byType(ServingSizePickerSheet),
      matching: find.byType(TextField),
    );
    // The old amount is selected, so the first digit typed replaces it.
    final controller = tester.widget<TextField>(field).controller!;
    expect(controller.selection.start, 0);
    expect(controller.selection.end, controller.text.length);

    await tester.enterText(field, '150');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(PremiumButton));
    await tester.pumpAndSettle();

    final entries = await entriesOn(day);
    expect(entries.single.portionAmount, 150);
    expect(find.byType(FoodPickerSheet), findsOneWidget);
    await flushTimers(tester);
  });

  testWidgets('the edit food button sits on a solid bar down to the edge', (
    tester,
  ) async {
    final food = await seedRecentFood();
    final entry = (await entriesOn(
      day.subtract(const Duration(days: 1)),
    )).single;
    await pumpAndOpen(
      tester,
      (context) => LogEntrySheet.forEntry(
        context,
        entry: entry,
        food: food,
        date: day.subtract(const Duration(days: 1)),
      ),
    );

    final bar = find.byKey(const ValueKey('log_entry_action_bar'));
    final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
    expect(tester.getRect(bar).bottom, screen.height);
    expect(tester.widget<Material>(bar).color!.a, 1.0);
    // Nothing scrolls underneath it.
    expect(
      tester.getRect(find.byType(ListView)).bottom,
      lessThanOrEqualTo(tester.getRect(bar).top),
    );
    await flushTimers(tester);
  });

  testWidgets('beverages can be logged by quantity or millilitres', (
    tester,
  ) async {
    final drink = await repo.createCustomFood(
      name: 'White energy drink',
      kcalPer100g: 3,
      proteinPer100g: 0,
      carbsPer100g: 0.6,
      fatPer100g: 0,
      servingAmount: 500,
      servingUnit: 'ml',
    );
    await pumpAndOpen(
      tester,
      (context) => LogEntrySheet.forFood(
        context,
        food: drink,
        date: day,
        initialMealKey: 'snack',
        askAmount: true,
      ),
    );

    final picker = find.byType(ServingSizePickerSheet);
    final field = find.descendant(of: picker, matching: find.byType(TextField));
    final controller = tester.widget<TextField>(field).controller!;
    expect(tester.widget<ServingSizePickerSheet>(picker).availableUnits, [
      'ml',
      'qty',
    ]);
    expect(controller.text, '500');

    await tester.enterText(field, '330');
    await tester.tap(find.text('qty'));
    await tester.pumpAndSettle();
    expect(controller.text, '0.66');
    await tester.tap(find.text('ml'));
    await tester.pumpAndSettle();
    expect(controller.text, '330');
    await tester.enterText(field, '500');
    await tester.tap(find.text('qty'));
    await tester.pumpAndSettle();
    expect(controller.text, '1');

    await tester.tap(find.widgetWithText(ElevatedButton, 'Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(PremiumButton));
    await tester.pumpAndSettle();

    final entry = (await entriesOn(day)).single;
    expect(entry.portionUnit, 'qty');
    expect(entry.portionAmount, 1);
    expect((await repo.macrosForEntry(entry)).kcal, 15);
    expect((await repo.macrosForEntry(entry)).carbsG, 3);
    await flushTimers(tester);
  });

  testWidgets('quick add paints behind the keyboard', (tester) async {
    tester.view.viewInsets = const FakeViewPadding(bottom: 900);
    addTearDown(tester.view.reset);
    await pumpAndOpen(
      tester,
      (context) => QuickAddSheet.show(context, date: day, mealKey: 'breakfast'),
    );

    final painted = find.descendant(
      of: find.byType(QuickAddSheet),
      matching: find.byWidgetPredicate(
        (w) => w is DecoratedBox && w.decoration is BoxDecoration,
      ),
    );
    final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
    expect(tester.getRect(painted.first).bottom, screen.height);
    await flushTimers(tester);
  });
}
