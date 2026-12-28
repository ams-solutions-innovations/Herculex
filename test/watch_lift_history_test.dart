import 'package:drift/drift.dart' show Value, Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/workouts/data/own_one_rep_max.dart';
import 'package:herculex/features/workouts/data/watch_lift_history.dart';
import 'package:herculex/features/workouts/data/workouts_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/test_database.dart';

void main() {
  late AppDatabase db;
  late WorkoutsRepository repo;
  late SharedPreferences prefs;
  late WatchLiftHistory history;

  Future<ExerciseCatalogData> exercise(
    String slug, {
    String equipment = 'Barbell',
    String modality = 'barbell',
  }) async {
    final id = await db
        .into(db.exerciseCatalog)
        .insert(
          ExerciseCatalogCompanion.insert(
            name: slug,
            slug: Value(slug),
            primaryMuscle: 'Chest',
            equipment: equipment,
            modality: Value(modality),
            mechanics: 'compound',
            force: 'push',
            plane: 'horizontal',
          ),
        );
    return (db.select(
      db.exerciseCatalog,
    )..where((t) => t.id.equals(id))).getSingle();
  }

  Future<void> workout(
    ExerciseCatalogData item,
    List<(double, int, {bool warmup, bool done})> sets, {
    required DateTime at,
    bool finished = true,
  }) async {
    final session = await repo.startSession(sessionUuid: '${item.slug}-$at');
    await (db.update(db.workoutSessions)..where((t) => t.id.equals(session)))
        .write(WorkoutSessionsCompanion(startedAt: Value(at)));
    final row = await repo.addExerciseToSession(
      sessionId: session,
      exerciseId: item.id,
    );
    for (final s in await repo.watchSetsForWorkoutExercise(row).first) {
      await repo.deleteSet(s.id);
    }
    for (final (weight, reps, :warmup, :done) in sets) {
      await repo.addSet(
        workoutExerciseId: row,
        weightKg: weight,
        reps: reps,
        isWarmup: warmup,
        isCompleted: done,
      );
    }
    if (finished) {
      await repo.endSession(session, endedAt: at.add(const Duration(hours: 1)));
    }
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    db = await openTestDatabase();
    repo = WorkoutsRepository(db, const SystemClock());
    history = WatchLiftHistory(db, prefs);
  });
  tearDown(() => db.close());

  test('last time is the last finished working set', () async {
    final item = await exercise('bench');
    await workout(item, [
      (100, 3, warmup: false, done: true),
    ], at: DateTime(2026, 12, 1));
    await workout(item, [
      (40, 10, warmup: true, done: true),
      (80, 8, warmup: false, done: true),
      (82.5, 6, warmup: false, done: true),
      (90, 2, warmup: false, done: false),
    ], at: DateTime(2026, 12, 8));
    await workout(
      item,
      [(120, 1, warmup: false, done: true)],
      at: DateTime(2026, 12, 9),
      finished: false,
    );

    final lift = (await history.of(item))!;
    expect((lift.lastWeightKg, lift.lastReps), (82.5, 6));
    // Best estimate across finished working sets: 100 kg for 3.
    expect(lift.bestOneRepMaxKg, closeTo(108, 1));
  });

  test('a typed-in 1RM beats the estimate', () async {
    final item = await exercise('squat');
    await workout(item, [
      (100, 5, warmup: false, done: true),
    ], at: DateTime(2026, 12, 1));
    await OwnOneRepMaxes.save(prefs, item, 150);

    expect((await history.of(item))!.bestOneRepMaxKg, 150);
  });

  test('an exercise never done has nothing', () async {
    final item = await exercise('deadlift');
    expect(await history.of(item), isNull);
  });

  test('assistance is never called a best', () async {
    final item = await exercise(
      'assisted-pull-up-machine-wide',
      equipment: 'Assisted Pull-Up Machine',
      modality: 'machine_selectorized',
    );
    await workout(item, [
      (30, 8, warmup: false, done: true),
    ], at: DateTime(2026, 12, 1));

    final lift = (await history.of(item))!;
    expect(lift.lastWeightKg, 30);
    expect(lift.bestOneRepMaxKg, isNull);
  });

  test('equipment tells the watch how to draw and step the load', () async {
    final bar = await exercise('row');
    final ez = await exercise('curl', equipment: 'EZ Bar');
    final smith = await exercise(
      'smith-press',
      equipment: 'Smith Machine',
      modality: 'smith',
    );
    expect(watchEquipment(bar, null), 'barbell');
    expect(watchEquipment(ez, null), 'other_bar');
    expect(watchEquipment(smith, null), 'smith');
    expect(watchEquipment(bar, 'dumbbell'), 'dumbbell');
  });

  // Without these the lookup reads every set ever logged, once per exercise,
  // on every push to the watch.
  test('a new install has the indexes the lookup filters on', () async {
    Future<bool> indexed(String table, String column) async {
      final rows = await db
          .customSelect(
            'SELECT 1 FROM pragma_index_list(?) i '
            'JOIN pragma_index_info(i.name) c WHERE c.name = ? AND c.seqno = 0',
            variables: [Variable(table), Variable(column)],
          )
          .get();
      return rows.isNotEmpty;
    }

    expect(await indexed('set_entries', 'workout_exercise_id'), isTrue);
    expect(await indexed('workout_exercises', 'exercise_id'), isTrue);
    expect(await indexed('workout_exercises', 'session_id'), isTrue);
  });
}
