import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/analytics/domain/training_snapshot.dart';
import 'package:herculex/features/profile/domain/profile.dart';
import 'package:herculex/features/workouts/domain/set_type.dart';
import 'package:herculex/features/workouts/domain/workout_energy_estimator.dart';

/// Shared builders for the workout energy tests.
final start = DateTime(2026, 10, 28, 10);
const profile = Profile(
  goal: FitnessGoal.maintenance,
  activityLevel: ActivityLevel.active,
  weightKg: 80,
  heightCm: 180,
  ageYears: 30,
  sex: BiologicalSex.male,
);

ResolvedSet entry({
  int id = 1,
  int sessionId = 1,
  String name = 'Back Squat',
  String category = 'strength',
  String mechanics = 'compound',
  String muscle = 'Quads',
  String pattern = 'squat',
  String metric = 'weight_reps',
  String force = 'push',
  String type = 'standard',
  String? meta,
  int reps = 10,
  double weight = 80,
  int? duration,
  double? distance,
  int? calories,
  int? rpe = 80,
  bool completed = true,
  bool warmup = false,
  int? atSeconds = 60,
  DateTime? sessionEndedAt,
}) => ResolvedSet(
  session: WorkoutSessionData(
    id: sessionId,
    startedAt: start,
    endedAt: sessionEndedAt,
  ),
  workoutExercise: WorkoutExerciseData(
    id: id,
    sessionId: sessionId,
    exerciseId: id,
    orderIndex: id,
    plannedAllowsAdvancedTechniques: false,
  ),
  exercise: ExerciseCatalogData(
    id: id,
    name: name,
    primaryMuscle: muscle,
    equipment: 'barbell',
    mechanics: mechanics,
    force: force,
    plane: 'axial',
    defaultRestSeconds: 120,
    isCustom: false,
    category: category,
    movementPattern: pattern,
    modality: 'barbell',
    cnsScore: 3,
    recoveryImpact: 3,
    loggingMetric: metric,
    supportsWeightedBodyweight: false,
    isReviewed: true,
  ),
  set: SetEntryData(
    id: id,
    workoutExerciseId: id,
    setIndex: id,
    weightKg: weight,
    reps: reps,
    rpeX10: rpe,
    isWarmup: warmup,
    isCompleted: completed,
    completedAt: atSeconds == null
        ? null
        : start.add(Duration(seconds: atSeconds)),
    setType: type,
    setTypeMetaJson: meta,
    durationSeconds: duration,
    distanceM: distance,
    calories: calories,
  ),
  setType: SetType.fromId(type),
  bands: const [],
  accessoryNames: const [],
  forearmMultiplier: 1,
);

WorkoutEnergyEstimate estimate(
  List<ResolvedSet> sets, {
  int seconds = 3600,
  Profile? person = profile,
  double? bf,
  double? weight,
  List<WorkoutHeartRate> hr = const [],
}) => WorkoutEnergyEstimator.estimate(
  snapshot: TrainingSnapshot(sets: sets, exerciseMuscles: const []),
  sessionId: 1,
  startedAt: start,
  endedAt: start.add(Duration(seconds: seconds)),
  profile: person,
  bodyFatPercent: bf,
  userWeightKg: weight,
  heartRates: hr,
);
