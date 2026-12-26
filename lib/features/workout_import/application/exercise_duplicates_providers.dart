import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/features/workout_import/application/workout_import_providers.dart';
import 'package:herculex/features/workout_import/data/exercise_duplicates_repository.dart';
import 'package:herculex/features/workouts/application/exercise_history_providers.dart';
import 'package:herculex/features/workouts/application/merged_exercises_provider.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';

final exerciseDuplicatesRepositoryProvider =
    Provider<ExerciseDuplicatesRepository>(
      (ref) => ExerciseDuplicatesRepository(
        ref.watch(appDatabaseProvider),
        ref.watch(sharedPreferencesProvider),
        ref.watch(workoutImportRepositoryProvider),
        ref.watch(exerciseHistoryRepositoryProvider),
      ),
    );

final exerciseDuplicatesProvider =
    FutureProvider.autoDispose<List<ExerciseDuplicate>>((ref) {
      ref
        ..watch(exerciseCatalogSnapshotProvider)
        ..watch(mergedExercisesProvider);
      return ref.watch(exerciseDuplicatesRepositoryProvider).find();
    });
