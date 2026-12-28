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
    final rows =
        await (_db.select(_db.setEntries).join([
                innerJoin(
                  _db.workoutExercises,
                  _db.workoutExercises.id.equalsExp(
                    _db.setEntries.workoutExerciseId,
                  ),
                ),
                innerJoin(
                  _db.workoutSessions,
                  _db.workoutSessions.id.equalsExp(
                    _db.workoutExercises.sessionId,
                  ),
                ),
              ])
              ..where(
                _db.workoutExercises.exerciseId.equals(exercise.id) &
                    _db.setEntries.deletedAt.isNull() &
                    _db.workoutExercises.deletedAt.isNull() &
                    _db.workoutSessions.deletedAt.isNull() &
                    _db.workoutSessions.endedAt.isNotNull() &
                    _db.setEntries.isCompleted.equals(true) &
                    _db.setEntries.isWarmup.equals(false),
              )
              ..orderBy([
                OrderingTerm.desc(_db.workoutSessions.startedAt),
                OrderingTerm.desc(_db.workoutSessions.id),
                OrderingTerm.desc(_db.setEntries.setIndex),
              ]))
            .get();
    final sets = [for (final row in rows) row.readTable(_db.setEntries)];

    // More assistance is easier, so it can never be a best; neither can a
    // hold or a carry.
    final comparable =
        !isMachineAssistedPullup(exercise.slug) &&
        effectiveLoggingMetric(exercise: exercise) == LoggingMetric.weightReps;
    double? best;
    if (comparable) {
      best = OwnOneRepMaxes.read(_prefs).of(exercise);
      if (best == null) {
        for (final set in sets) {
          final estimate = OneRepMax.estimate(
            weightKg: set.weightKg,
            reps: set.reps,
          );
          if (estimate != null && (best == null || estimate > best)) {
            best = estimate;
          }
        }
      }
    }
    final last = sets.firstOrNull;
    if (last == null && best == null) return null;
    return LiftHistory(
      lastWeightKg: last?.weightKg,
      lastReps: last?.reps,
      bestOneRepMaxKg: best,
    );
  }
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
