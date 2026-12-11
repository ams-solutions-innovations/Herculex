import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/nutrition/data/nutrition_repository.dart';
import 'package:herculex/features/nutrition/data/openfoodfacts_client.dart';
import 'package:herculex/features/nutrition/presentation/sheets/eaten_at_picker_sheet.dart';
import 'package:herculex/features/nutrition/presentation/sheets/log_entry_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
import '../../support/test_database.dart';

/// Opens the picker from a button and keeps what it answers.
Future<Future<EatenAtChoice?> Function()> _host(
  WidgetTester tester, {
  required DateTime diaryDate,
  required DateTime now,
  DateTime? current,
}) async {
  EatenAtChoice? answer;
  var answered = false;
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              answer = await EatenAtPickerSheet.show(
                context,
                diaryDate: diaryDate,
                now: now,
                current: current,
              );
              answered = true;
            },
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  return () async {
    expect(answered, isTrue);
    return answer;
  };
}

void main() {
  final now = DateTime(2026, 12, 8, 21, 0);

  group('EatenAtPickerSheet', () {
    testWidgets('Just now sets the eating time to the clock', (tester) async {
      final result = await _host(
        tester,
        diaryDate: DateTime(2026, 12, 8),
        now: now,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Just now'));
      await tester.pumpAndSettle();

      expect((await result())?.eatenAt, now);
    });

    testWidgets('1 h ago is an hour before the clock', (tester) async {
      final result = await _host(
        tester,
        diaryDate: DateTime(2026, 12, 8),
        now: now,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('1 h ago'));
      await tester.pumpAndSettle();

      expect((await result())?.eatenAt, DateTime(2026, 12, 8, 20));
    });

    testWidgets('quick choices are only offered for today', (tester) async {
      await _host(tester, diaryDate: DateTime(2026, 12, 7), now: now);
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text('Just now'), findsNothing);
      expect(find.text('Pick time…'), findsOneWidget);
    });

    testWidgets('picking 00:30 on yesterday\'s diary stores today 00:30', (
      tester,
    ) async {
      final result = await _host(
        tester,
        diaryDate: DateTime(2026, 12, 7),
        now: now,
        // The picker opens on the current value; 00:30 is already set.
        current: DateTime(2026, 12, 8, 0, 30),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Pick time…'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect((await result())?.eatenAt, DateTime(2026, 12, 8, 0, 30));
    });

    testWidgets('Clear time answers with no time, and only when one is set', (
      tester,
    ) async {
      await _host(tester, diaryDate: DateTime(2026, 12, 8), now: now);
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('Clear time'), findsNothing);
    });

    testWidgets('Clear time removes the time', (tester) async {
      final result = await _host(
        tester,
        diaryDate: DateTime(2026, 12, 8),
        now: now,
        current: DateTime(2026, 12, 8, 18),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Clear time'));
      await tester.pumpAndSettle();

      expect((await result())?.eatenAt, isNull);
      expect(await result(), isNotNull, reason: 'cleared, not cancelled');
    });

    testWidgets('closing the sheet answers null', (tester) async {
      final result = await _host(
        tester,
        diaryDate: DateTime(2026, 12, 8),
        now: now,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expect(await result(), isNull);
    });
  });

  group('the food sheet', () {
    late AppDatabase db;
    late NutritionRepository repo;
    final clock = FakeClock(DateTime(2026, 12, 8, 21));

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      db = await openTestDatabase();
      clock.set(DateTime(2026, 12, 8, 21));
      repo = NutritionRepository(db, OpenFoodFactsClient(), clock);
    });
    tearDown(() => db.close());

    Future<void> openSheet(WidgetTester tester, FoodData food) async {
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
                  onPressed: () => LogEntrySheet.forFood(
                    context,
                    food: food,
                    date: DateTime(2026, 12, 8),
                    initialMealKey: 'dinner',
                  ),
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

    testWidgets('always offers Eaten at, set to Not set', (tester) async {
      final food = await repo.createCustomFood(name: 'Rice', kcalPer100g: 130);
      await openSheet(tester, food);

      expect(find.text('Eaten at'), findsOneWidget);
      expect(find.text('Not set'), findsOneWidget);

      // A timer the sheet starts outlives the test otherwise.
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(minutes: 1));
    });
  });
}
