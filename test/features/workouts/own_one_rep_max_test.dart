import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/synced_preferences.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/workouts/data/own_one_rep_max.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/test_database.dart';
import 'support/exercise_history_seed.dart';

void main() {
  late AppDatabase db;
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    db = await openTestDatabase();
  });
  tearDown(() => db.close());

  Future<ExerciseCatalogData> row(int id) => (db.select(
    db.exerciseCatalog,
  )..where((t) => t.id.equals(id))).getSingle();

  test('a custom exercise is found by its sync id on another phone', () async {
    final custom = await row(await seedExercise(db));
    expect(custom.slug, isNull);
    await OwnOneRepMaxes.save(prefs, custom, 90);

    // The same exercise has another local id there.
    final elsewhere = custom.copyWith(id: custom.id + 500);
    expect(OwnOneRepMaxes.read(prefs).of(elsewhere), 90);
    final other = await row(await seedExercise(db, name: 'Other'));
    expect(OwnOneRepMaxes.read(prefs).of(other), isNull);
  });

  test('follows the account', () async {
    final custom = await row(await seedExercise(db));
    await OwnOneRepMaxes.save(prefs, custom, 90);
    expect(prefs.getKeys().single, startsWith(OwnOneRepMaxes.prefix));
    expect(SyncedPreferenceKeys.isSynced(prefs.getKeys().single), isTrue);
  });

  test('null removes it, and a broken value is ignored', () async {
    final custom = await row(await seedExercise(db));
    await OwnOneRepMaxes.save(prefs, custom, 90);
    await OwnOneRepMaxes.save(prefs, custom, null);
    expect(OwnOneRepMaxes.read(prefs).isEmpty, isTrue);
    await prefs.setString('${OwnOneRepMaxes.prefix}bench', 'nonsense');
    expect(OwnOneRepMaxes.read(prefs).isEmpty, isTrue);
  });
}
