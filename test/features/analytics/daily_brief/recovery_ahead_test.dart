// "Tomorrow, legs ~75%": the recovery engine asked about a time that has not
// come yet, with no training in between.

import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/analytics/domain/muscle_recovery_v3.dart';
import 'package:herculex/features/analytics/domain/training_snapshot.dart';
import 'package:herculex/features/workouts/domain/set_type.dart';

final _now = DateTime(2026, 12, 14, 8);

ResolvedSet _squat(int id) {
  final at = DateTime(2026, 12, 13, 18);
  return ResolvedSet(
    session: WorkoutSessionData(id: 1, startedAt: at),
    workoutExercise: const WorkoutExerciseData(
      id: 1,
      sessionId: 1,
      exerciseId: 1,
      orderIndex: 0,
      plannedAllowsAdvancedTechniques: false,
    ),
    exercise: const ExerciseCatalogData(
      id: 1,
      name: 'Squat',
      primaryMuscle: 'Quads',
      equipment: 'Barbell',
      mechanics: 'compound',
      force: 'push',
      plane: 'sagittal',
      defaultRestSeconds: 180,
      isCustom: false,
      category: 'strength',
      modality: 'barbell',
      cnsScore: 8,
      recoveryImpact: 5,
      loggingMetric: 'weight_reps',
      supportsWeightedBodyweight: false,
      isReviewed: true,
    ),
    set: SetEntryData(
      id: id,
      workoutExerciseId: 1,
      setIndex: id,
      weightKg: 120,
      reps: 5,
      rpeX10: 90,
      isWarmup: false,
      isCompleted: true,
      completedAt: at,
      setType: 'standard',
    ),
    setType: SetType.fromId('standard'),
    bands: const [],
    accessoryNames: const [],
    forearmMultiplier: 1,
  );
}

int _quads(TrainingSnapshot snapshot, DateTime asOf) =>
    MuscleRecoveryV3.compute(
      snapshot: snapshot,
      externalWorkouts: const [],
      asOf: asOf,
    ).firstWhere((m) => m.muscle == 'Quads').recoveryScore;

void main() {
  test('asked about later, it only recovers', () {
    final snapshot = TrainingSnapshot(
      // Few enough sets that the score does not bottom out at zero.
      sets: [for (var i = 0; i < 2; i++) _squat(i)],
      exerciseMuscles: const [],
    );
    final before = _quads(snapshot, _now);

    final tomorrow = _quads(snapshot, _now.addDays(1));
    final later = _quads(snapshot, _now.addDays(2));

    expect(before, lessThan(MuscleRecoveryV3.recoveredScoreThreshold));
    expect(tomorrow, greaterThan(before));
    expect(later, greaterThanOrEqualTo(tomorrow));
    expect(_quads(snapshot, _now), before);
  });
}
