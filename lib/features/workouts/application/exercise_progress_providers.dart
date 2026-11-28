import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/features/analytics/domain/training_snapshot.dart';
import 'package:herculex/features/workouts/application/workout_target_providers.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/features/workouts/domain/equipment_variants.dart';
import 'package:herculex/features/workouts/domain/exercise_progress.dart';
import 'package:herculex/features/workouts/domain/logging_metric.dart';
import 'package:herculex/features/workouts/domain/next_session_preview.dart';

/// Like the analytics snapshot, but with warmups: the history lists them.
final _historySnapshotProvider = FutureProvider.autoDispose<TrainingSnapshot>((
  ref,
) {
  // Reloads when a workout is completed or edited.
  ref.watch(recentSessionsProvider);
  return TrainingSnapshot.load(
    ref.watch(appDatabaseProvider),
    includeWarmups: true,
  );
});

/// Records, trend and session history of one exercise.
final exerciseProgressProvider = FutureProvider.autoDispose
    .family<ExerciseProgress, int>((ref, exerciseId) async {
      final snapshot = await ref.watch(_historySnapshotProvider.future);
      final catalog = await ref.watch(exerciseCatalogSnapshotProvider.future);
      final exercise = catalog.find(exerciseId);
      if (exercise == null) {
        return ExerciseProgress.from(
          const [],
          exerciseId: exerciseId,
          metric: LoggingMetric.weightReps,
        );
      }
      return ExerciseProgress.from(
        snapshot.sets,
        exerciseId: exerciseId,
        metric: LoggingMetric.fromId(exercise.loggingMetric),
        assisted: isMachineAssistedPullup(exercise.slug),
      );
    });

/// The next workout's target, for the equipment used last time.
final nextSessionPreviewProvider = FutureProvider.autoDispose
    .family<NextSessionPreview?, int>((ref, exerciseId) async {
      // Changing the progression strategy changes the target.
      ref.watch(exerciseProgressionProvider(exerciseId));
      final goal = ref.watch(workoutProgressionGoalProvider);
      final progress = await ref.watch(
        exerciseProgressProvider(exerciseId).future,
      );
      final catalog = await ref.watch(exerciseCatalogSnapshotProvider.future);
      final exercise = catalog.find(exerciseId);
      if (exercise == null || progress.isEmpty) return null;
      return ref
          .watch(workoutTargetsRepositoryProvider)
          .previewNextSession(
            exercise,
            equipmentVariant: progress.sessions.first.topSet.equipmentVariant,
            goal: goal,
          );
    });
