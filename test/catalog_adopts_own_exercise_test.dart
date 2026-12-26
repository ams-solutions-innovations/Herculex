import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/data/local/exercise_importer.dart';

import 'support/test_database.dart';

/// The Hevy import created custom exercises for names the catalog did not
/// have. When the catalog later gains one under that same name, the user must
/// keep one exercise with its history, not get a second one next to it.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Kept word for word as Hevy writes them.
  const adopted = {
    'Warm Up': 'time',
    'Stretching': 'time',
    'Kettlebell Curl': 'weight_reps',
    'Kettlebell Around the World': 'weight_reps',
    'Front Raise (Barbell)': 'weight_reps',
    'Triceps Extension (Cable)': 'weight_reps',
    'Leg Raise Parallel Bars': 'reps',
    'Kneeling Pulldown (band)': 'weight_reps',
  };

  test('a custom exercise of the same name becomes the catalog one', () async {
    final db = await openTestDatabase();
    addTearDown(db.close);
    final catalog = db.exerciseCatalog;
    Future<List<ExerciseCatalogData>> named(String name) =>
        (db.select(catalog)..where((t) => t.name.equals(name))).get();

    final ids = <String, int>{};
    for (final name in adopted.keys) {
      await (db.delete(catalog)..where((t) => t.name.equals(name))).go();
      ids[name] = await db
          .into(catalog)
          .insert(
            ExerciseCatalogCompanion.insert(
              name: name,
              primaryMuscle: 'Core',
              equipment: 'Other',
              mechanics: 'isolation',
              force: 'push',
              plane: 'none',
              isCustom: const Value(true),
            ),
          );
    }

    await ExerciseImporter.runFromJson(
      db,
      File('assets/data/exercises.json').readAsStringSync(),
      movementsJson: File('assets/data/movements.json').readAsStringSync(),
    );

    for (final MapEntry(key: name, value: metric) in adopted.entries) {
      final row = (await named(name)).single;
      expect(row.id, ids[name], reason: name);
      expect(row.slug, isNotNull, reason: name);
      expect(row.loggingMetric, metric, reason: name);
    }
  });

  test('a warm-up or a stretch is no working set for a muscle', () async {
    final db = await openTestDatabase();
    addTearDown(db.close);
    for (final name in ['Warm Up', 'Stretching', 'Yoga', 'Pilates']) {
      final row = await (db.select(
        db.exerciseCatalog,
      )..where((t) => t.name.equals(name))).getSingle();
      final muscles = await (db.select(
        db.exerciseMuscles,
      )..where((t) => t.exerciseId.equals(row.id))).get();
      expect({for (final m in muscles) m.role}, {'stabilizer'}, reason: name);
    }
  });
}
