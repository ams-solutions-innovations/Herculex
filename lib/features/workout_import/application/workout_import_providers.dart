import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/features/workout_import/data/hevy_routines_repository.dart';
import 'package:herculex/features/workout_import/data/import_log_store.dart';
import 'package:herculex/features/workout_import/data/workout_import_repository.dart';
import 'package:herculex/features/workout_import/domain/hevy_csv.dart';
import 'package:herculex/features/workout_import/domain/hevy_routine.dart';
import 'package:herculex/features/workout_import/domain/import_log_entry.dart';
import 'package:herculex/features/workout_import/domain/imported_workout.dart';
import 'package:herculex/features/workout_import/domain/replace_review.dart';
import 'package:herculex/features/workouts/application/merged_exercises_provider.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';

final workoutImportRepositoryProvider = Provider<WorkoutImportRepository>((
  ref,
) {
  return WorkoutImportRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(workoutsRepositoryProvider),
    merged: ref.watch(mergedExercisesProvider),
  );
});

final hevyRoutinesRepositoryProvider = Provider<HevyRoutinesRepository>(
  (ref) => HevyRoutinesRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(templatesRepositoryProvider),
  ),
);

final hevyRoutinesProvider = StreamProvider.autoDispose<HevyRoutines>(
  (ref) => ref.watch(hevyRoutinesRepositoryProvider).watch(),
);

final importLogStoreProvider = Provider<ImportLogStore>((ref) {
  return ImportLogStore(ref.watch(sharedPreferencesProvider));
});

/// The logbook, newest first. Invalidated after every import and undo.
final importLogProvider = Provider<List<ImportLogEntry>>((ref) {
  return ref.watch(importLogStoreProvider).entries();
});

sealed class WorkoutImportState {
  const WorkoutImportState();
}

final class ImportIdle extends WorkoutImportState {
  const ImportIdle();
}

final class ImportBusy extends WorkoutImportState {
  final String message;
  const ImportBusy(this.message);
}

/// A file was read and checked; waiting for the user to confirm.
final class ImportReady extends WorkoutImportState {
  final ImportSource source;
  final List<ImportedWorkout> workouts;
  final ImportPreview preview;
  const ImportReady(this.source, this.workouts, this.preview);
}

final class ImportDone extends WorkoutImportState {
  final ImportLogEntry entry;
  const ImportDone(this.entry);
}

final class ImportFailed extends WorkoutImportState {
  final String message;
  const ImportFailed(this.message);
}

final workoutImportControllerProvider =
    NotifierProvider.autoDispose<WorkoutImportController, WorkoutImportState>(
      WorkoutImportController.new,
    );

class WorkoutImportController extends AutoDisposeNotifier<WorkoutImportState> {
  @override
  WorkoutImportState build() => const ImportIdle();

  /// Reads a Hevy export and works out what importing it would do.
  Future<void> readHevyExport(String csvText) async {
    state = const ImportBusy('Reading your Hevy export…');
    try {
      final workouts = parseHevyCsv(csvText);
      if (workouts.isEmpty) {
        state = const ImportFailed('That file has no workouts in it.');
        return;
      }
      final preview = await ref
          .read(workoutImportRepositoryProvider)
          .preview(ImportSource.hevy, workouts);
      state = ImportReady(ImportSource.hevy, workouts, preview);
    } on HevyCsvFormatException catch (e) {
      state = ImportFailed(e.message);
    }
  }

  /// Writes what [ImportReady] showed. [choices] is what the user decided
  /// for each health summary the import describes in full, keyed by the
  /// summary's session id; none means every summary is replaced.
  Future<void> confirm({Map<int, ReplaceChoice> choices = const {}}) async {
    final ready = state;
    if (ready is! ImportReady) return;
    state = ImportBusy('Importing ${ready.preview.newWorkouts} workouts…');
    try {
      final outcome = await ref
          .read(workoutImportRepositoryProvider)
          .importWorkouts(ready.source, ready.workouts, choices: choices);
      final now = ref.read(clockProvider).now();
      final entry = ImportLogEntry(
        id: '${ready.source.id}-${now.microsecondsSinceEpoch}',
        source: ready.source,
        importedAt: now,
        workouts: outcome.workouts,
        sets: outcome.sets,
        skipped: outcome.skipped,
        createdExercises: outcome.createdExercises,
        sessionUuids: outcome.sessionUuids,
      );
      if (outcome.workouts > 0) {
        await ref.read(importLogStoreProvider).add(entry);
        ref.invalidate(importLogProvider);
      }
      state = ImportDone(entry);
    } on Exception catch (e) {
      state = ImportFailed('Import failed, nothing was saved. ($e)');
    }
  }

  void reset() => state = const ImportIdle();

  /// For failures before a file is read, such as the picker not opening.
  void fail(String message) => state = ImportFailed(message);

  /// Removes everything [entry] imported. Returns how many workouts went.
  Future<int> undo(ImportLogEntry entry) async {
    final removed = await ref
        .read(workoutImportRepositoryProvider)
        .undo(entry.sessionUuids);
    await ref
        .read(importLogStoreProvider)
        .replace(entry.markUndone(ref.read(clockProvider).now()));
    ref.invalidate(importLogProvider);
    return removed;
  }
}
