/// Categories of achievements and records that can trigger an in-app celebration.
enum AchievementType {
  /// New 1RM or all-time heaviest weight for an exercise.
  weightPr,

  /// Most reps ever achieved at a specific weight.
  repPr,

  /// All-time highest single-session tonnage/volume for an exercise.
  exerciseTonnagePr,

  /// All-time highest volume for a muscle group (e.g. Chest) in a single workout.
  muscleGroupVolumePr,

  /// All-time record for a specific accessory combo (e.g. Raw / No Belt).
  accessoryPr,

  /// All-time highest total session volume/tonnage for a full workout.
  workoutTonnagePr,

  /// All-time longest workout session completed.
  longestWorkout,

  /// All-time longest completed fast.
  longestFast,

  /// Target fasting duration unlocked (e.g. 16:8 goal reached).
  fastingTarget,

  /// Streak milestone for workouts or fasting.
  streakMilestone,

  /// Total workout count milestone (e.g. 10th, 50th, 100th workout).
  workoutMilestone,

  /// Daily protein or macro target reached.
  proteinGoal,

  /// Minimum calories or protein floor reached for the day.
  minimumReached,

  /// Exercise substitution or replacement in a workout.
  exerciseSubstitution,

  /// General workout action notification (e.g. set deleted, target applied).
  workoutAction,

  /// Extensible custom celebration.
  custom,
}

extension AchievementRecord on AchievementType {
  /// A personal record on an exercise or a muscle: what gets the PR moment.
  bool get isRecord => switch (this) {
    AchievementType.weightPr ||
    AchievementType.repPr ||
    AchievementType.exerciseTonnagePr ||
    AchievementType.muscleGroupVolumePr ||
    AchievementType.accessoryPr => true,
    _ => false,
  };
}

/// How long the PR moment stays up if nobody closes it.
const kPrMomentHold = Duration(seconds: 6);
