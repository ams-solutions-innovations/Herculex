import 'package:drift/drift.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/workouts/data/workouts_repository.dart';
import 'package:herculex/features/workouts/domain/past_workout.dart';
import 'package:uuid/uuid.dart';

/// Saves a workout that already happened.
class PastWorkoutsRepository {
  PastWorkoutsRepository(this._db, this._workouts);

  final AppDatabase _db;
  final WorkoutsRepository _workouts;

  /// Writes the session already finished, so it never shows up as the live
  /// one. Without [caloriesKcal] the usual estimate is stored.
  Future<int> log({
    required WorkoutStyle style,
    required DateTime startedAt,
    required Duration length,
    int? caloriesKcal,
  }) async {
    final endedAt = startedAt.add(length);
    final id = await _db
        .into(_db.workoutSessions)
        .insert(
          WorkoutSessionsCompanion.insert(
            name: Value(style.sessionName),
            icon: Value(style.icon),
            startedAt: startedAt,
            endedAt: Value(endedAt),
            sessionUuid: Value(const Uuid().v4()),
          ),
        );
    try {
      await _workouts.endSession(
        id,
        endedAt: endedAt,
        caloriesBurned: caloriesKcal,
      );
    } catch (_) {
      // Whoever retries must not end up with the workout twice.
      await _workouts.deleteSession(id);
      rethrow;
    }
    return id;
  }

  /// Closes the editor's work on a logged workout.
  ///
  /// Nobody ticks off the sets of a workout that is over, so every set with a
  /// value counts as done; empty ones are dropped. Set times are cleared: a
  /// tick made today would put the set on the wrong day.
  Future<void> closeExercises(int sessionId, {int? caloriesKcal}) async {
    final session = await (_db.select(
      _db.workoutSessions,
    )..where((s) => s.id.equals(sessionId))).getSingleOrNull();
    final endedAt = session?.endedAt;
    if (endedAt == null) return;
    final exerciseIds = _db.selectOnly(_db.workoutExercises)
      ..addColumns([_db.workoutExercises.id])
      ..where(_db.workoutExercises.sessionId.equals(sessionId));
    await (_db.update(_db.setEntries)..where(
          (s) =>
              s.workoutExerciseId.isInQuery(exerciseIds) &
              (s.reps.isBiggerThanValue(0) |
                  s.durationSeconds.isBiggerThanValue(0) |
                  s.distanceM.isBiggerThanValue(0) |
                  s.calories.isBiggerThanValue(0)),
        ))
        .write(const SetEntriesCompanion(isCompleted: Value(true)));
    await (_db.update(_db.setEntries)
          ..where((s) => s.workoutExerciseId.isInQuery(exerciseIds)))
        .write(const SetEntriesCompanion(completedAt: Value(null)));
    await _workouts.endSession(
      sessionId,
      endedAt: endedAt,
      caloriesBurned: caloriesKcal,
    );
  }
}
