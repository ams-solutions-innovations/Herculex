import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/workouts/data/templates_repository.dart';
import 'package:herculex/features/workouts/data/workouts_repository.dart';
import 'package:herculex/features/workouts/domain/routine_keep.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/test_database.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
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

  group('what a phone workout offers to keep', () {
    late WorkoutsRepository workouts;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      workouts = WorkoutsRepository(db, const SystemClock());
    });

    Future<int> started() => templates.startSessionFromTemplate(templateId);

    Future<List<WorkoutExerciseData>> performed(int sessionId) =>
        (db.select(db.workoutExercises)
              ..where((e) => e.sessionId.equals(sessionId))
              ..orderBy([(e) => OrderingTerm(expression: e.orderIndex)]))
            .get();

    Future<void> tickAll(int sessionId) async {
      for (final row in await performed(sessionId)) {
        for (final set in await (db.select(
          db.setEntries,
        )..where((s) => s.workoutExerciseId.equals(row.id))).get()) {
          await workouts.updateSet(setId: set.id, isCompleted: true);
        }
      }
    }

    test('nothing for a workout done as planned', () async {
      final sessionId = await started();
      await tickAll(sessionId);
      expect(await templates.pendingRoutineKeep(sessionId), isNull);
    });

    test('nothing for a workout without a routine', () async {
      final sessionId = await workouts.startSession(sessionUuid: 'free');
      await workouts.addExerciseToSession(
        sessionId: sessionId,
        exerciseId: ids['a']!,
      );
      expect(await templates.pendingRoutineKeep(sessionId), isNull);
    });

    test('an added set and a new exercise, then nothing once kept', () async {
      final sessionId = await started();
      await tickAll(sessionId);
      await workouts.addSet(
        workoutExerciseId: (await performed(sessionId)).first.id,
        weightKg: 62.5,
        reps: 8,
        isCompleted: true,
      );
      final added = await workouts.addExerciseToSession(
        sessionId: sessionId,
        exerciseId: ids['c']!,
      );
      await workouts.addSet(
        workoutExerciseId: added,
        weightKg: 20,
        reps: 12,
        isCompleted: true,
      );

      final pending = (await templates.pendingRoutineKeep(sessionId))!;
      expect(pending.templateName, 'Push A');
      expect(pending.keep.extraSets, {ids['a']: 1});
      expect(pending.keep.added.map((e) => e.exerciseId), [ids['c']]);
      expect(pending.names[ids['c']], 'c');

      await templates.keepSessionChanges(
        templateId: pending.templateId,
        keep: pending.keep,
      );
      expect(await templates.pendingRoutineKeep(sessionId), isNull);
    });

    // The watch asks about anything added, logged or not; the phone does too.
    test('an added set and exercise count before they are logged', () async {
      final sessionId = await started();
      await workouts.addSet(
        workoutExerciseId: (await performed(sessionId)).first.id,
        weightKg: 62.5,
        reps: 8,
      );
      await workouts.addExerciseToSession(
        sessionId: sessionId,
        exerciseId: ids['c']!,
      );

      final pending = (await templates.pendingRoutineKeep(sessionId))!;
      expect(pending.keep.extraSets, {ids['a']: 1});
      expect(pending.keep.added.map((e) => e.exerciseId), [ids['c']]);
    });

    test('an added warm-up is not an extra set', () async {
      final sessionId = await started();
      await workouts.addSet(
        workoutExerciseId: (await performed(sessionId)).first.id,
        weightKg: 20,
        reps: 10,
        isWarmup: true,
      );
      expect(await templates.pendingRoutineKeep(sessionId), isNull);
    });

    test('a swapped exercise', () async {
      final sessionId = await started();
      await workouts.substituteExercise(
        workoutExerciseId: (await performed(sessionId)).last.id,
        newExerciseId: ids['d']!,
      );
      await tickAll(sessionId);

      final pending = (await templates.pendingRoutineKeep(sessionId))!;
      expect(pending.keep.swapped.single.from, ids['b']);
      expect(pending.keep.swapped.single.to, ids['d']);
      expect(pending.keep.added, isEmpty);
    });
  });
}
