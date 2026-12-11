import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/nutrition/data/nutrition_repository.dart';
import 'package:herculex/features/nutrition/data/openfoodfacts_client.dart';

import '../../support/fake_clock.dart';
import '../../support/test_database.dart';

void main() {
  late AppDatabase db;
  late NutritionRepository repo;
  final clock = FakeClock(DateTime(2026, 12, 8, 21));
  final day = DateTime(2026, 12, 8);

  setUp(() async {
    db = await openTestDatabase();
    clock.set(DateTime(2026, 12, 8, 21));
    repo = NutritionRepository(db, OpenFoodFactsClient(), clock);
  });
  tearDown(() => db.close());

  Future<FoodEntryData> only() async =>
      (await repo.watchEntriesForDate(day).first).single;

  test('eating time round-trips and loggedAt stays the logging time', () async {
    await repo.logQuickAdd(
      date: day,
      kcal: 500,
      mealKey: 'dinner',
      eatenAt: DateTime(2026, 12, 8, 18, 30),
    );

    final entry = await only();
    expect(entry.eatenAt, DateTime(2026, 12, 8, 18, 30));
    expect(entry.loggedAt, DateTime(2026, 12, 8, 21));
  });

  test('an entry logged without a time has no eating time', () async {
    await repo.logQuickAdd(date: day, kcal: 500, mealKey: 'dinner');

    expect((await only()).eatenAt, isNull);
  });

  test('updateEntry sets the time and clearEatenAt removes it', () async {
    await repo.logQuickAdd(date: day, kcal: 500, mealKey: 'dinner');
    final id = (await only()).id;

    await repo.updateEntry(id: id, eatenAt: DateTime(2026, 12, 8, 19));
    expect((await only()).eatenAt, DateTime(2026, 12, 8, 19));

    await repo.updateEntry(id: id, servings: 1);
    expect(
      (await only()).eatenAt,
      DateTime(2026, 12, 8, 19),
      reason: 'an edit that does not mention the time leaves it',
    );

    await repo.updateEntry(id: id, clearEatenAt: true);
    expect((await only()).eatenAt, isNull);
  });

  test('the diary orders by eating time when it is set', () async {
    // Logged in this order, eaten in the opposite one.
    clock.set(DateTime(2026, 12, 8, 20));
    await repo.logQuickAdd(
      date: day,
      kcal: 100,
      name: 'dinner',
      mealKey: 'dinner',
      eatenAt: DateTime(2026, 12, 8, 19),
    );
    clock.set(DateTime(2026, 12, 8, 20, 5));
    await repo.logQuickAdd(
      date: day,
      kcal: 100,
      name: 'lunch',
      mealKey: 'lunch',
      eatenAt: DateTime(2026, 12, 8, 13),
    );
    clock.set(DateTime(2026, 12, 8, 20, 10));
    await repo.logQuickAdd(
      date: day,
      kcal: 100,
      name: 'later',
      mealKey: 'snack',
    );

    final names = (await repo.watchEntriesForDate(day).first)
        .map((e) => e.snapshotName)
        .toList();
    expect(names, ['lunch', 'dinner', 'later']);
  });

  test(
    'timedEntriesBetween returns only timed, non-deleted entries in range',
    () async {
      await repo.logQuickAdd(
        date: day,
        kcal: 1,
        name: 'in',
        eatenAt: DateTime(2026, 12, 8, 18),
      );
      await repo.logQuickAdd(
        date: day,
        kcal: 1,
        name: 'early',
        eatenAt: DateTime(2026, 12, 8, 9),
      );
      await repo.logQuickAdd(
        date: day,
        kcal: 1,
        name: 'gone',
        eatenAt: DateTime(2026, 12, 8, 19),
      );
      await repo.logQuickAdd(date: day, kcal: 1, name: 'untimed');
      final gone = (await repo.watchEntriesForDate(day).first).firstWhere(
        (e) => e.snapshotName == 'gone',
      );
      await repo.deleteEntry(gone.id);

      final found = await repo.timedEntriesBetween(
        DateTime(2026, 12, 8, 12),
        DateTime(2026, 12, 8, 23),
      );

      expect(found.map((e) => e.snapshotName), ['in']);
    },
  );

  test('timedEntriesBetween includes its start and excludes its end', () async {
    await repo.logQuickAdd(
      date: day,
      kcal: 1,
      name: 'start',
      eatenAt: DateTime(2026, 12, 8, 12),
    );
    await repo.logQuickAdd(
      date: day,
      kcal: 1,
      name: 'end',
      eatenAt: DateTime(2026, 12, 8, 14),
    );

    final found = await repo.timedEntriesBetween(
      DateTime(2026, 12, 8, 12),
      DateTime(2026, 12, 8, 14),
    );

    expect(found.map((e) => e.snapshotName), ['start']);
  });

  test('datesWithUntimedEntries finds days with untimed food', () async {
    await repo.logQuickAdd(date: day, kcal: 1, name: 'untimed');
    await repo.logQuickAdd(
      date: DateTime(2026, 12, 7),
      kcal: 1,
      name: 'timed',
      eatenAt: DateTime(2026, 12, 7, 12),
    );

    final days = await repo.datesWithUntimedEntries({
      '2026-12-06',
      '2026-12-07',
      '2026-12-08',
    });

    expect(days, {'2026-12-08'});
    expect(await repo.datesWithUntimedEntries({}), isEmpty);
  });
}
