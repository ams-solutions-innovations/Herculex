import 'package:drift/drift.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/workouts/data/own_one_rep_max.dart';
import 'package:herculex/features/workouts/domain/equipment_variants.dart';
import 'package:herculex/features/workouts/domain/logging_metric.dart';
import 'package:herculex/features/workouts/domain/one_rep_max.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What the watch shows under Log set, and the best it colours weights against.
class LiftHistory {
  const LiftHistory({this.lastWeightKg, this.lastReps, this.bestOneRepMaxKg});

  final double? lastWeightKg;
  final int? lastReps;
  final double? bestOneRepMaxKg;

  /// Missing values are left out, never sent as 0.
  Map<String, Object> toWatchJson() => {
    'lastWeight': ?lastWeightKg,
    'lastReps': ?lastReps,
    'bestOneRepMaxKg': ?bestOneRepMaxKg,
  };
}

class WatchLiftHistory {
  const WatchLiftHistory(this._db, this._prefs);

  final AppDatabase _db;
  final SharedPreferences _prefs;

  /// Null for an exercise never done and without a typed-in 1RM.
  Future<LiftHistory?> of(ExerciseCatalogData exercise) async {
    final done =
        _db.workoutExercises.exerciseId.equals(exercise.id) &
        _db.setEntries.deletedAt.isNull() &
        _db.workoutExercises.deletedAt.isNull() &
        _db.workoutSessions.deletedAt.isNull() &
        _db.workoutSessions.endedAt.isNotNull() &
        _db.setEntries.isCompleted.equals(true) &
        _db.setEntries.isWarmup.equals(false);
    // This runs for every exercise on every push, so only the newest set is
    // read back, never the whole history.
    final newest =
        await (_db.select(_db.setEntries).join(_workoutJoins())
              ..where(done)
              ..orderBy([
                OrderingTerm.desc(_db.workoutSessions.startedAt),
                OrderingTerm.desc(_db.workoutSessions.id),
                OrderingTerm.desc(_db.setEntries.setIndex),
              ])
              ..limit(1))
            .getSingleOrNull();
    final last = newest?.readTable(_db.setEntries);

    // More assistance is easier, so it can never be a best; neither can a
    // hold or a carry.
    final comparable =
        !isMachineAssistedPullup(exercise.slug) &&
        effectiveLoggingMetric(exercise: exercise) == LoggingMetric.weightReps;
    double? best;
    if (comparable) {
      best = OwnOneRepMaxes.read(_prefs).of(exercise);
      best ??= await _bestEstimate(done);
    }
    if (last == null && best == null) return null;
    return LiftHistory(
      lastWeightKg: last?.weightKg,
      lastReps: last?.reps,
      bestOneRepMaxKg: best,
    );
  }

  /// The highest estimate across the sets matching [done]. Repeats of the
  /// same weight and reps give the same number, so SQLite drops them first.
  Future<double?> _bestEstimate(Expression<bool> done) async {
    final weight = _db.setEntries.weightKg;
    final reps = _db.setEntries.reps;
    final pairs =
        await (_db.selectOnly(_db.setEntries, distinct: true)
              ..addColumns([weight, reps])
              ..join(_workoutJoins())
              ..where(done))
            .get();
    double? best;
    for (final pair in pairs) {
      final estimate = OneRepMax.estimate(
        weightKg: pair.read(weight)!,
        reps: pair.read(reps)!,
      );
      if (estimate != null && (best == null || estimate > best)) {
        best = estimate;
      }
    }
    return best;
  }

  /// A set's exercise and session, filtered on but not read back.
  List<Join> _workoutJoins() => [
    innerJoin(
      _db.workoutExercises,
      _db.workoutExercises.id.equalsExp(_db.setEntries.workoutExerciseId),
      useColumns: false,
    ),
    innerJoin(
      _db.workoutSessions,
      _db.workoutSessions.id.equalsExp(_db.workoutExercises.sessionId),
      useColumns: false,
    ),
  ];
}

/// How the watch should draw and step the load: the per-log variant if there is
/// one, otherwise the catalogue's. Only a real barbell has the 20 kg floor, so
/// EZ, trap and other bars travel as `other_bar`.
String watchEquipment(ExerciseCatalogData item, String? variant) {
  if (variant != null) return variant;
  final equipment = item.equipment.toLowerCase();
  if (item.modality != 'barbell') return item.modality;
  if (equipment == 'barbell') return 'barbell';
  return equipment.contains('bar') || equipment == 'landmine'
      ? 'other_bar'
      : equipment;
}
