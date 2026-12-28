import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/features/workouts/data/workout_heart_repository.dart';
import 'package:herculex/features/workouts/domain/workout_heart_summary.dart';

/// Heart rate of one workout; null without any. Updates when the watch
/// delivers after the result is already on screen.
final workoutHeartProvider = StreamProvider.autoDispose
    .family<WorkoutHeartSummary?, int>(
      (ref, sessionId) => WorkoutHeartRepository(
        ref.watch(appDatabaseProvider),
      ).watch(sessionId),
    );
