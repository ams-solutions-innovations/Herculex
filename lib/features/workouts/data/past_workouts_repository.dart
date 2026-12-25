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
  /// one.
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
      if (caloriesKcal == null) await _leaveCaloriesOpen(id);
    } catch (_) {
      // Whoever retries must not end up with the workout twice.
      await _workouts.deleteSession(id);
      rethrow;
    }
    return id;
  }

  /// Counts every set with a value as done, dated to the end of the workout.
  ///
  /// Nobody ticks off the sets of a workout that is over, and a tick made
  /// today would put a set on the wrong day. Recovery and weekly figures skip
  /// a set without a time.
  Future<void> tickFilledSets(int sessionId) async {
    final endedAt = (await _session(sessionId))?.endedAt;
    if (endedAt == null) return;
    await (_db.update(_db.setEntries)..where(
          (s) =>
              _inSession(s, sessionId) &
              (s.reps.isBiggerThanValue(0) |
                  s.durationSeconds.isBiggerThanValue(0) |
                  s.distanceM.isBiggerThanValue(0) |
                  s.calories.isBiggerThanValue(0)),
        ))
        .write(const SetEntriesCompanion(isCompleted: Value(true)));
    await (_db.update(_db.setEntries)
          ..where((s) => _inSession(s, sessionId) & s.isCompleted.equals(true)))
        .write(SetEntriesCompanion(completedAt: Value(endedAt)));
  }

  /// Closes the editor's work on a logged workout: empty sets are dropped.
  Future<void> closeExercises(int sessionId, {int? caloriesKcal}) async {
    final endedAt = (await _session(sessionId))?.endedAt;
    if (endedAt == null) return;
    await tickFilledSets(sessionId);
    await _workouts.endSession(
      sessionId,
      endedAt: endedAt,
      caloriesBurned: caloriesKcal,
    );
    if (caloriesKcal == null) await _leaveCaloriesOpen(sessionId);
  }

  /// Without a single set there is nothing to estimate from, and "0 kcal"
  /// would read as a measurement.
  Future<void> _leaveCaloriesOpen(int sessionId) async {
    final sets = await (_db.select(
      _db.setEntries,
    )..where((s) => _inSession(s, sessionId))).get();
    if (sets.isEmpty) await _workouts.updateSessionCalories(sessionId, null);
  }

  Future<WorkoutSessionData?> _session(int id) => (_db.select(
    _db.workoutSessions,
  )..where((s) => s.id.equals(id))).getSingleOrNull();

  Expression<bool> _inSession($SetEntriesTable set, int sessionId) =>
      set.workoutExerciseId.isInQuery(
        _db.selectOnly(_db.workoutExercises)
          ..addColumns([_db.workoutExercises.id])
          ..where(_db.workoutExercises.sessionId.equals(sessionId)),
      );
}
