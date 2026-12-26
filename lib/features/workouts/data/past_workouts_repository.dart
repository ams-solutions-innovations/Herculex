import 'dart:math';

import 'package:drift/drift.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/workouts/data/planned_session_resolver.dart';
import 'package:herculex/features/workouts/data/workout_targets_repository.dart';
import 'package:herculex/features/workouts/data/workouts_repository.dart';
import 'package:herculex/features/workouts/domain/past_workout.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

/// Saves a workout that already happened.
class PastWorkoutsRepository {
  PastWorkoutsRepository(this._db, this._workouts);

  final AppDatabase _db;
  final WorkoutsRepository _workouts;

  /// Gives a finished workout without exercises those of a template. Every
  /// set counts as done, with the reps and weight the template asks for, or
  /// last time's where it names none: never the next step up, which would
  /// record progress nobody made.
  Future<WorkoutSessionData> fillFromTemplate(
    int sessionId,
    int templateId,
  ) async {
    final session = (await _session(sessionId))!;
    final resolver = PlannedSessionResolver(_db);
    await resolver.materialize(
      await resolver.resolveTemplate(templateId),
      startedAt: session.startedAt,
      intoSessionId: sessionId,
    );
    final targetsRepository = WorkoutTargetsRepository(
      _db,
      const SystemClock(),
      await SharedPreferences.getInstance(),
    );
    final exercises = await (_db.select(
      _db.workoutExercises,
    )..where((t) => t.sessionId.equals(sessionId))).get();
    for (final row in exercises) {
      final exercise = await (_db.select(
        _db.exerciseCatalog,
      )..where((t) => t.id.equals(row.exerciseId))).getSingle();
      final sets =
          await (_db.select(_db.setEntries)
                ..where((s) => s.workoutExerciseId.equals(row.id))
                ..orderBy([(s) => OrderingTerm(expression: s.setIndex)]))
              .get();
      final targets = await targetsRepository.resolve(
        exercise: exercise,
        workoutExercise: row,
        sets: sets,
        nextMode: false,
      );
      final before = await _workouts.lastPerformanceSnapshotFor(
        exercise.id,
        equipmentVariant: row.equipmentVariant ?? exercise.modality,
      );
      final placeOf = <bool, int>{};
      for (final set in sets) {
        final target = targets[set.id];
        final place = placeOf.update(
          set.isWarmup,
          (n) => n + 1,
          ifAbsent: () => 0,
        );
        final done = [
          ...?before?.sets.where((s) => s.isWarmup == set.isWarmup),
        ];
        final last = done.isEmpty ? null : done[min(place, done.length - 1)];
        await (_db.update(
          _db.setEntries,
        )..where((s) => s.id.equals(set.id))).write(
          SetEntriesCompanion(
            reps: Value(_repsDone(set, last) ?? target?.reps ?? 0),
            weightKg: Value(
              set.plannedWeightKg ??
                  (set.plannedPercentOf1Rm == null ? last?.weightKg : null) ??
                  target?.weightKg ??
                  0,
            ),
          ),
        );
      }
    }
    await tickFilledSets(sessionId);
    return (await _session(sessionId))!;
  }

  /// Last time's reps where they fit the plan's range, else its lower end.
  static int? _repsDone(SetEntryData planned, SetEntryData? last) {
    final from = planned.plannedRepsMin;
    if (from == null) return last?.reps;
    final to = planned.plannedRepsMax ?? from;
    final reps = last?.reps;
    return reps != null && reps >= from && reps <= to ? reps : from;
  }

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
    await _dateDoneSets(sessionId, endedAt);
  }

  Future<void> _dateDoneSets(int sessionId, DateTime at) =>
      (_db.update(_db.setEntries)..where(
            (s) => _inSession(s, sessionId) & s.isCompleted.equals(true),
          ))
          .write(SetEntriesCompanion(completedAt: Value(at)));

  /// Closes the editor's work on a logged workout: empty sets are dropped.
  /// Without [tickFilled] only the ticked sets stay.
  Future<void> closeExercises(
    int sessionId, {
    int? caloriesKcal,
    bool tickFilled = true,
  }) async {
    final endedAt = (await _session(sessionId))?.endedAt;
    if (endedAt == null) return;
    if (tickFilled) {
      await tickFilledSets(sessionId);
    } else {
      await _dateDoneSets(sessionId, endedAt);
    }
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
