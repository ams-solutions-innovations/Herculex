import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/workouts/data/past_workouts_repository.dart';
import 'package:herculex/features/workouts/data/workouts_repository.dart';
import 'package:herculex/features/workouts/domain/past_workout.dart';

import '../../support/fake_clock.dart';
import '../../support/test_database.dart';

void main() {
  final now = DateTime(2026, 12, 19, 18);
  final start = DateTime(2026, 12, 18, 7);
  late AppDatabase db;
  late WorkoutsRepository workouts;
  late PastWorkoutsRepository repo;

  setUp(() async {
    db = await openTestDatabase();
    workouts = WorkoutsRepository(db, FakeClock(now));
    repo = PastWorkoutsRepository(db, workouts);
  });
  tearDown(() => db.close());

  Future<WorkoutSessionData> session(int id) => (db.select(
    db.workoutSessions,
  )..where((s) => s.id.equals(id))).getSingle();

  Future<List<SetEntryData>> sets() => (db.select(
    db.setEntries,
  )..orderBy([(s) => OrderingTerm.asc(s.id)])).get();

  Future<int> log({int? kcal}) => repo.log(
    style: WorkoutStyle.running,
    startedAt: start,
    length: const Duration(minutes: 40),
    caloriesKcal: kcal,
  );

  Future<int> exerciseIn(int sessionId) async {
    final exercise = await (db.select(
      db.exerciseCatalog,
    )..limit(1)).getSingle();
    return db
        .into(db.workoutExercises)
        .insert(
          WorkoutExercisesCompanion.insert(
            sessionId: sessionId,
            exerciseId: exercise.id,
            orderIndex: 0,
          ),
        );
  }

  Future<void> set(
    int workoutExerciseId,
    int index, {
    int reps = 0,
    DateTime? tickedAt,
  }) => db
      .into(db.setEntries)
      .insert(
        SetEntriesCompanion.insert(
          workoutExerciseId: workoutExerciseId,
          setIndex: index,
          weightKg: 60,
          reps: reps,
          isCompleted: Value(tickedAt != null),
          completedAt: Value(tickedAt),
        ),
      );

  test('a logged workout is finished and never the live one', () async {
    final id = await log(kcal: 420);

    final row = await session(id);
    expect(row.name, 'Running');
    expect(row.icon, '🏃');
    expect(row.startedAt, start);
    expect(row.endedAt, start.add(const Duration(minutes: 40)));
    expect(row.caloriesBurned, 420);
    expect(row.sessionUuid, isNotNull);
    expect(await workouts.watchActiveSession().first, isNull);
    expect((await workouts.watchHistorySessions().first).map((s) => s.id), [
      id,
    ]);
  });

  test('a save that fails halfway leaves no workout behind', () async {
    final failing = PastWorkoutsRepository(
      db,
      WorkoutsRepository(
        db,
        FakeClock(now),
        calorieEstimator: (_, _) async => throw StateError('no estimate'),
      ),
    );

    await expectLater(
      failing.log(
        style: WorkoutStyle.yoga,
        startedAt: start,
        length: const Duration(minutes: 30),
      ),
      throwsStateError,
    );

    expect(await workouts.watchHistorySessions().first, isEmpty);
  });

  test(
    'closing the editor counts every filled set, dated to the workout',
    () async {
      final id = await log(kcal: 420);
      final we = await exerciseIn(id);
      await set(we, 0, reps: 8, tickedAt: now);
      await set(we, 1, reps: 6);
      await set(we, 2);

      await repo.closeExercises(id, caloriesKcal: 420);

      final rows = await sets();
      expect(rows.map((s) => s.reps), [8, 6]);
      expect(rows.every((s) => s.isCompleted), isTrue);
      // Recovery and weekly figures skip a set without a time.
      final end = start.add(const Duration(minutes: 40));
      expect(rows.map((s) => s.completedAt), [end, end]);
      final row = await session(id);
      expect(row.name, 'Running');
      expect(row.endedAt, start.add(const Duration(minutes: 40)));
      expect(row.caloriesBurned, 420);
    },
  );

  test('an exercise left empty is dropped', () async {
    final id = await log();
    final we = await exerciseIn(id);
    await set(we, 0);

    await repo.closeExercises(id);

    expect(await sets(), isEmpty);
    expect(await db.select(db.workoutExercises).get(), isEmpty);
    final row = await session(id);
    expect(row.endedAt, isNotNull);
    expect(row.caloriesBurned, isNull);
  });

  // "0 kcal" would read as a measurement; nothing was measured.
  test('without typed calories or sets, none are stored', () async {
    final id = await log();

    expect((await session(id)).caloriesBurned, isNull);
  });

  test('ticking filled sets leaves the empty ones to the editor', () async {
    final id = await log();
    final we = await exerciseIn(id);
    await set(we, 0, reps: 8);
    await set(we, 1);

    await repo.tickFilledSets(id);

    final rows = await sets();
    expect(rows.map((s) => s.isCompleted), [true, false]);
    expect(rows.map((s) => s.completedAt), [
      start.add(const Duration(minutes: 40)),
      null,
    ]);
  });
}
