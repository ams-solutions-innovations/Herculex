import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/core/utils/units.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/analytics/domain/training_snapshot.dart';
import 'package:herculex/features/workouts/domain/exercise_progress.dart';
import 'package:herculex/features/workouts/domain/logging_metric.dart';
import 'package:herculex/features/workouts/presentation/widgets/exercise_progress_format.dart';

import '../../support/test_database.dart';
import 'support/exercise_history_seed.dart';

void main() {
  late AppDatabase db;
  late int exerciseId;

  setUp(() async {
    db = await openTestDatabase();
    exerciseId = await seedExercise(db);
  });

  tearDown(() => db.close());

  Future<ExerciseProgress> load({
    LoggingMetric metric = LoggingMetric.weightReps,
  }) async {
    final snapshot = await TrainingSnapshot.load(db, includeWarmups: true);
    return ExerciseProgress.from(
      snapshot.sets,
      exerciseId: exerciseId,
      metric: metric,
    );
  }

  Future<int> workout(
    int day,
    List<SeedSet> sets, {
    String name = 'Push Day',
    bool finished = true,
  }) => seedWorkout(
    db,
    exerciseId: exerciseId,
    start: DateTime(2026, 10, day, 18),
    sets: sets,
    name: name,
    finished: finished,
  );

  const format = ExerciseProgressFormat(
    weight: WeightFormat(MeasurementUnit.metric),
    distance: DistanceFormat(MeasurementUnit.metric),
    measure: ExerciseMeasure.e1rm,
  );

  test('warmups are listed but count towards nothing', () async {
    await workout(1, [warmup(140, 3), work(100, 5), work(100, 5)]);

    final progress = await load();
    final session = progress.sessions.single;

    expect(session.sets.map((s) => s.label), ['W', '1', '2']);
    expect(session.workingSets, 2);
    expect(session.total, 1000);
    expect(progress.heaviest!.value, 100);
  });

  test('an unfinished workout is not history yet', () async {
    await workout(1, [work(100, 5)]);
    await workout(2, [work(120, 5)], finished: false);

    final progress = await load();

    expect(progress.sessions, hasLength(1));
    expect(progress.heaviest!.value, 100);
  });

  test('a session is a record only when it beats an earlier one', () async {
    await workout(1, [work(100, 5)]);
    await workout(2, [work(100, 5)]);
    await workout(3, [work(95, 5), work(102.5, 5)]);

    final progress = await load();
    final newest = progress.sessions.first;

    expect(progress.sessions.map((s) => s.isRecord), [true, false, false]);
    expect(newest.sets.map((s) => s.isRecord), [false, true]);
    expect(newest.isHeaviestEver, isTrue);
    expect(progress.bestMeasure!.date, DateTime(2026, 10, 3, 18));
  });

  test('a heavy double is a record by weight even with a lower e1RM', () async {
    await workout(1, [work(100, 6)]);
    await workout(2, [work(105, 2)]);

    final newest = (await load()).sessions.first;

    expect(newest.isRecord, isTrue);
    expect(newest.isHeaviestEver, isTrue);
    expect(newest.best, lessThan(newest.previous!.best!));
    expect(format.comparison(newest), 'Heaviest weight ever on this lift');
  });

  test('sets above twelve reps estimate no one-rep max', () async {
    await workout(1, [work(60, 15)]);

    final progress = await load();

    expect(progress.bestMeasure, isNull);
    expect(progress.mostReps!.value, 15);
    expect(progress.series(), isEmpty);
    expect(progress.series(totals: true), hasLength(1));
  });

  test('the comparison names the top set and the volume change', () async {
    await workout(1, [work(100, 5), work(100, 5)]);
    await workout(2, [work(102.5, 5), work(102.5, 5)]);
    await workout(3, [work(102.5, 6)]);
    await workout(4, [work(102.5, 6)]);

    final sessions = (await load()).sessions;

    expect(format.changeChip(sessions[2].change!), '▲ 2.5 kg');
    expect(format.changeChip(sessions[1].change!), '▲ 1 rep');
    expect(format.changeChip(sessions[0].change!), 'same');
    expect(sessions.last.change, isNull);
    expect(
      format.comparison(sessions[1]),
      'vs Oct 2: +1 rep top set · −410 kg volume',
    );
    expect(format.comparison(sessions[0]), 'vs Oct 3: same top set');
  });

  test('the 30-day gain compares with what stood before it', () async {
    await workout(1, [work(100, 1)]);
    await workout(28, [work(110, 1)]);

    final progress = await load();
    final now = DateTime(2026, 11, 2);

    expect(progress.bestGainWithin(const Duration(days: 30), now), 10);
    expect(progress.bestGainWithin(const Duration(days: 90), now), isNull);
  });

  test('the series runs oldest first from the requested date', () async {
    await workout(1, [work(100, 1)]);
    await workout(10, [work(90, 1)]);
    await workout(20, [work(105, 1)]);

    final points = (await load()).series(since: DateTime(2026, 10, 5));

    expect(points.map((p) => p.value), [90, 105]);
    expect(points.map((p) => p.isRecord), [false, true]);
  });

  test('equal rep records go to the heavier set', () async {
    await workout(1, [work(90, 6)]);
    await workout(2, [work(100, 6)]);
    await workout(3, [work(95, 6)]);

    expect((await load()).mostReps!.set!.set.weightKg, 100);
  });

  test('the workout filter is offered only when it narrows the list', () async {
    await workout(1, [work(100, 5)]);
    await workout(2, [work(100, 5)]);
    expect((await load()).mostFrequentWorkoutName, isNull);

    await workout(3, [work(100, 5)], name: 'Upper');
    expect((await load()).mostFrequentWorkoutName, 'Push Day');
  });

  test('work without a load is judged by its own measure', () async {
    await workout(1, [work(0, 8), work(0, 6)]);
    await workout(2, [work(0, 11)]);

    final progress = await load(metric: LoggingMetric.reps);

    expect(progress.measure, ExerciseMeasure.reps);
    expect(progress.bestMeasure!.value, 11);
    expect(progress.bestSessionTotal!.value, 14);
    expect(progress.sessions.first.isRecord, isTrue);
    expect(progress.heaviest, isNull);
  });

  test('weighted calisthenics e1RM subtracts bodyweight snapshot', () async {
    final dipId = await db
        .into(db.exerciseCatalog)
        .insert(
          ExerciseCatalogCompanion.insert(
            name: 'Weighted Dip Test',
            primaryMuscle: 'Chest',
            equipment: 'Bodyweight',
            mechanics: 'compound',
            force: 'push',
            plane: 'vertical',
            modality: const Value('bodyweight'),
            loggingMetric: const Value('reps'),
            supportsWeightedBodyweight: const Value(true),
          ),
        );
    final sessionId = await db
        .into(db.workoutSessions)
        .insert(
          WorkoutSessionsCompanion.insert(
            startedAt: DateTime(2026, 12, 21, 18),
            endedAt: Value(DateTime(2026, 12, 21, 19)),
          ),
        );
    final weId = await db
        .into(db.workoutExercises)
        .insert(
          WorkoutExercisesCompanion.insert(
            sessionId: sessionId,
            exerciseId: dipId,
            orderIndex: 0,
            equipmentVariant: const Value('weighted'),
          ),
        );
    await db
        .into(db.setEntries)
        .insert(
          SetEntriesCompanion.insert(
            workoutExerciseId: weId,
            setIndex: 1,
            weightKg: 25,
            reps: 8,
            bodyweightKg: const Value(84),
            isCompleted: const Value(true),
          ),
        );

    final snapshot = await TrainingSnapshot.load(db, includeWarmups: true);
    final progress = ExerciseProgress.from(
      snapshot.sets,
      exerciseId: dipId,
      metric: LoggingMetric.weightReps,
      variant: 'weighted',
    );

    // (84 + 25) * avg(Epley 8, Brzycki 8) - 84 ≈ 52.7 kg added (not 136.7 kg).
    expect(progress.bestMeasure!.value, closeTo(52.69, 0.2));
  });
}
