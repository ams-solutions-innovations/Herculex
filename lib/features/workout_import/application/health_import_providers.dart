import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/features/dashboard/application/dashboard_providers.dart';
import 'package:herculex/features/health/application/health_providers.dart';
import 'package:herculex/features/health/data/health_service.dart';
import 'package:herculex/features/health/domain/health_read_state.dart';
import 'package:herculex/features/workout_import/application/workout_import_providers.dart';
import 'package:herculex/features/workout_import/data/handled_health_workouts_store.dart';
import 'package:herculex/features/workout_import/data/health_workout_mapper.dart';
import 'package:herculex/features/workout_import/domain/health_workout.dart';
import 'package:herculex/features/workout_import/domain/import_log_entry.dart';
import 'package:herculex/features/workout_import/domain/imported_workout.dart';

/// The health store of this phone, as an import source.
final healthImportSourceProvider = Provider<ImportSource>(
  (ref) => ref.watch(platformCapabilitiesProvider).isAndroid
      ? ImportSource.healthConnect
      : ImportSource.appleHealth,
);

final handledHealthWorkoutsStoreProvider = Provider<HandledHealthWorkoutsStore>(
  (ref) => HandledHealthWorkoutsStore(ref.watch(sharedPreferencesProvider)),
);

/// How far back the import screen looks. Health Connect hands out older data
/// only with a separate history permission, which Herculex does not ask for.
final healthImportDaysProvider = Provider<int>(
  (ref) => ref.watch(platformCapabilitiesProvider).isAndroid ? 30 : 90,
);

final healthWorkoutImporterProvider = Provider<HealthWorkoutImporter>(
  HealthWorkoutImporter.new,
);

class HealthReadException implements Exception {
  final String message;
  const HealthReadException(this.message);
}

/// Reading from and adding to Herculex, shared by the screen and the card.
/// Callers check the account's own Health grant first.
class HealthWorkoutImporter {
  final Ref _ref;
  HealthWorkoutImporter(this._ref);

  Future<List<HealthWorkout>> read(int days) async {
    final result = await _ref.read(healthServiceProvider).readWorkouts(days);
    final label = _ref.read(healthImportSourceProvider).label;
    switch (result.status) {
      case HealthReadStatus.available:
      case HealthReadStatus.empty:
        return selectHealthWorkouts([
          for (final point in result.value ?? const [])
            ?healthWorkoutFrom(point),
        ]);
      case _:
        throw HealthReadException('Herculex could not read $label.');
    }
  }

  /// Imports [workouts], writes the logbook entry and marks them handled.
  Future<ImportLogEntry> add(List<ImportedWorkout> workouts) async {
    final source = _ref.read(healthImportSourceProvider);
    final outcome = await _ref
        .read(workoutImportRepositoryProvider)
        .importWorkouts(source, workouts);
    await _ref.read(handledHealthWorkoutsStoreProvider).add([
      for (final w in workouts) ?w.externalId,
    ]);
    final now = _ref.read(clockProvider).now();
    final entry = ImportLogEntry(
      id: '${source.id}-${now.microsecondsSinceEpoch}',
      source: source,
      importedAt: now,
      workouts: outcome.workouts,
      sets: outcome.sets,
      skipped: outcome.skipped,
      createdExercises: outcome.createdExercises,
      sessionUuids: outcome.sessionUuids,
    );
    if (outcome.workouts > 0) {
      await _ref.read(importLogStoreProvider).add(entry);
      _ref.invalidate(importLogProvider);
    }
    return entry;
  }
}

/// How far back the Home card looks for a workout Herculex does not have.
const _suggestionDays = 7;

/// Counts the returns to the app. The Home card reads the health store again
/// on each one: a workout finished just after a sync would otherwise stay
/// hidden until the next sync, up to 15 minutes later.
final healthWorkoutsRefreshProvider = StateProvider<int>((ref) => 0);

/// The last week of the health store, read again after each health sync and
/// each return to the app.
/// Empty without this account's own grant: the card never prompts.
final _recentHealthWorkoutsProvider =
    FutureProvider.autoDispose<List<HealthWorkout>>((ref) async {
      if (!ref.watch(platformCapabilitiesProvider).hasHealthPlatform) {
        return const [];
      }
      if (!ref.watch(healthServiceProvider).hasOwnGrant) return const [];
      ref.watch(lastHealthSyncTimestampProvider);
      ref.watch(healthWorkoutsRefreshProvider);
      try {
        final read = await ref
            .watch(healthWorkoutImporterProvider)
            .read(_suggestionDays);
        return suggestibleHealthWorkouts(read);
      } on HealthReadException {
        return const [];
      }
    });

/// Recent workouts that are neither in Herculex nor already added or
/// dismissed, newest first.
final missedHealthWorkoutsProvider =
    FutureProvider.autoDispose<List<HealthWorkout>>((ref) async {
      // A workout logged or imported meanwhile takes it off the card.
      ref.watch(completedSessionDatesProvider);
      final recent = await ref.watch(_recentHealthWorkoutsProvider.future);
      final handled = ref.read(handledHealthWorkoutsStoreProvider).ids();
      final candidates = {
        for (final w in recent)
          if (!handled.contains(w.id)) w.id: w,
      };
      if (candidates.isEmpty) return const [];
      final preview = await ref.read(workoutImportRepositoryProvider).preview(
        ref.read(healthImportSourceProvider),
        [for (final w in candidates.values) w.toImported()],
      );
      return List.unmodifiable([
        for (final w in preview.fresh.reversed) ?candidates[w.externalId],
      ]);
    });

sealed class HealthImportState {
  const HealthImportState();
}

final class HealthImportIdle extends HealthImportState {
  const HealthImportIdle();
}

final class HealthImportBusy extends HealthImportState {
  final String message;
  const HealthImportBusy(this.message);
}

/// Waiting for the user to pick and confirm.
final class HealthImportReady extends HealthImportState {
  final ImportPreview preview;

  /// External ids of the ticked workouts.
  final Set<String> selected;
  const HealthImportReady(this.preview, this.selected);

  List<ImportedWorkout> get chosen => [
    for (final w in preview.fresh)
      if (selected.contains(w.externalId)) w,
  ];
}

final class HealthImportDone extends HealthImportState {
  final int workouts;
  const HealthImportDone(this.workouts);
}

final class HealthImportFailed extends HealthImportState {
  final String message;
  const HealthImportFailed(this.message);
}

final healthImportControllerProvider =
    NotifierProvider.autoDispose<HealthImportController, HealthImportState>(
      HealthImportController.new,
    );

class HealthImportController extends AutoDisposeNotifier<HealthImportState> {
  @override
  HealthImportState build() => const HealthImportIdle();

  /// Reads the health store and works out what is new. Asks for access first
  /// when this account has not granted it: sessions are synced to the account,
  /// while the permission belongs to the phone.
  Future<void> find() async {
    final source = ref.read(healthImportSourceProvider);
    final service = ref.read(healthServiceProvider);
    state = HealthImportBusy('Reading ${source.label}…');
    try {
      if (!service.hasOwnGrant &&
          !await service.requestPermissions(source.label)) {
        state = HealthImportFailed('Herculex could not read ${source.label}.');
        return;
      }
      final read = await ref
          .read(healthWorkoutImporterProvider)
          .read(ref.read(healthImportDaysProvider));
      final preview = await ref.read(workoutImportRepositoryProvider).preview(
        source,
        [for (final w in read) w.toImported()],
      );
      state = HealthImportReady(preview, {
        for (final w in preview.fresh) ?w.externalId,
      });
    } on HealthReadException catch (e) {
      state = HealthImportFailed(e.message);
    } on Exception catch (e) {
      state = HealthImportFailed(
        'Herculex could not read ${source.label}. ($e)',
      );
    }
  }

  void toggle(String externalId) {
    final ready = state;
    if (ready is! HealthImportReady) return;
    state = HealthImportReady(
      ready.preview,
      ready.selected.contains(externalId)
          ? ready.selected.difference({externalId})
          : ready.selected.union({externalId}),
    );
  }

  Future<void> confirm() async {
    final ready = state;
    if (ready is! HealthImportReady || ready.selected.isEmpty) return;
    state = const HealthImportBusy('Adding workouts…');
    try {
      final entry = await ref
          .read(healthWorkoutImporterProvider)
          .add(ready.chosen);
      state = HealthImportDone(entry.workouts);
    } on Exception catch (e) {
      state = HealthImportFailed('Import failed, nothing was saved. ($e)');
    }
  }

  void reset() => state = const HealthImportIdle();
}
