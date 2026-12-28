import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/workouts/data/templates_repository.dart';
import 'package:herculex/features/workouts/domain/routine_keep.dart';

import 'support/test_database.dart';

void main() {
  late AppDatabase db;
  late TemplatesRepository templates;
  late int templateId;
  late Map<String, int> ids;

  Future<int> exercise(String name) => db
      .into(db.exerciseCatalog)
      .insert(
        ExerciseCatalogCompanion.insert(
          name: name,
          slug: Value(name),
          primaryMuscle: 'Chest',
          equipment: 'Barbell',
          mechanics: 'compound',
          force: 'push',
          plane: 'horizontal',
        ),
      );

  Future<List<TemplateExerciseData>> rows() =>
      (db.select(db.templateExercises)
            ..where((t) => t.templateId.equals(templateId))
            ..orderBy([(t) => OrderingTerm(expression: t.orderIndex)]))
          .get();
  Future<List<(int?, double?)>> sets(int templateExerciseId) async => [
    for (final s in await templates.getTemplateSets(templateExerciseId))
      (s.targetReps, s.targetWeightKg),
  ];

  setUp(() async {
    db = await openTestDatabase();
    templates = TemplatesRepository(db);
    ids = {
      for (final n in ['a', 'b', 'c', 'd']) n: await exercise(n),
    };
    templateId = (await templates.createTemplate(name: 'Push A')).id;
    for (final name in ['a', 'b']) {
      await templates.addExerciseToTemplate(
        templateId: templateId,
        exerciseId: ids[name]!,
        targetSets: 2,
        targetRepsMin: 8,
        targetWeightKg: name == 'a' ? 60 : 30,
      );
    }
  });
  tearDown(() => db.close());

  test('adds, swaps and grows, and removes nothing', () async {
    await templates.keepSessionChanges(
      templateId: templateId,
      keep: RoutineKeep(
        added: [
          KeptExercise(
            exerciseId: ids['c']!,
            sets: const [
              KeptSet(weightKg: 40, reps: 12),
              KeptSet(weightKg: 40, reps: 10),
            ],
          ),
        ],
        swapped: [KeptSwap(from: ids['b']!, to: ids['d']!)],
        extraSets: {ids['a']!: 1},
      ),
    );

    final after = await rows();
    expect(after.map((e) => e.exerciseId), [ids['a'], ids['d'], ids['c']]);
    expect(await sets(after[0].id), [(8, 60.0), (8, 60.0), (8, 60.0)]);
    expect(after[0].targetSets, 3);
    // The old exercise's load means nothing on the new one.
    expect(await sets(after[1].id), [(8, null), (8, null)]);
    expect(await sets(after[2].id), [(12, 40.0), (10, 40.0)]);
    expect(after[2].targetSets, 2);
  });

  test('an exercise already in the routine is not doubled', () async {
    await templates.keepSessionChanges(
      templateId: templateId,
      keep: RoutineKeep(
        added: [KeptExercise(exerciseId: ids['a']!, sets: const [])],
      ),
    );
    expect(await rows(), hasLength(2));
  });

  test('a routine deleted meanwhile is left alone', () async {
    await templates.deleteTemplate(templateId);
    await templates.keepSessionChanges(
      templateId: templateId,
      keep: RoutineKeep(extraSets: {ids['a']!: 1}),
    );
    expect(await db.select(db.templateExercises).get(), isEmpty);
  });
}
