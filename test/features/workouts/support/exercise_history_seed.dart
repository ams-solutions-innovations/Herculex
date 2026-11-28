import 'package:drift/drift.dart';
import 'package:herculex/data/local/database.dart';

/// One set as the history tests seed it.
typedef SeedSet = ({double kg, int reps, bool warmup, int? rpeX10});

SeedSet work(double kg, int reps, {int? rpeX10}) =>
    (kg: kg, reps: reps, warmup: false, rpeX10: rpeX10);

SeedSet warmup(double kg, int reps) =>
    (kg: kg, reps: reps, warmup: true, rpeX10: null);

Future<int> seedExercise(AppDatabase db, {String name = 'Barbell Press'}) => db
    .into(db.exerciseCatalog)
    .insert(
      ExerciseCatalogCompanion.insert(
        name: name,
        primaryMuscle: 'Chest',
        equipment: 'Barbell',
        mechanics: 'compound',
        force: 'push',
        plane: 'horizontal',
        modality: const Value('barbell'),
      ),
    );

/// A finished workout (unless [finished] is false) containing [sets] of
/// [exerciseId]. Returns the session id.
Future<int> seedWorkout(
  AppDatabase db, {
  required int exerciseId,
  required DateTime start,
  required List<SeedSet> sets,
  String name = 'Push Day',
  bool finished = true,
}) async {
  final sessionId = await db
      .into(db.workoutSessions)
      .insert(
        WorkoutSessionsCompanion.insert(
          startedAt: start,
          name: Value(name),
          endedAt: Value(
            finished ? start.add(const Duration(minutes: 50)) : null,
          ),
        ),
      );
  final workoutExerciseId = await db
      .into(db.workoutExercises)
      .insert(
        WorkoutExercisesCompanion.insert(
          sessionId: sessionId,
          exerciseId: exerciseId,
          orderIndex: 0,
        ),
      );
  for (final (index, set) in sets.indexed) {
    await db
        .into(db.setEntries)
        .insert(
          SetEntriesCompanion.insert(
            workoutExerciseId: workoutExerciseId,
            setIndex: index,
            weightKg: set.kg,
            reps: set.reps,
            isWarmup: Value(set.warmup),
            rpeX10: Value(set.rpeX10),
            isCompleted: const Value(true),
          ),
        );
  }
  return sessionId;
}
