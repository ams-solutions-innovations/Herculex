import 'dart:async';
import 'package:drift/drift.dart' as drift;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/utils/units.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/analytics/application/analytics_providers.dart';
import 'package:herculex/features/dashboard/application/dashboard_providers.dart';
import 'package:herculex/features/gamification/application/gamification_providers.dart';
import 'package:herculex/features/health/application/health_providers.dart';
import 'package:herculex/features/nutrition/application/nutrition_providers.dart';
import 'package:herculex/features/nutrition/data/wear_sync_service.dart';
import 'package:herculex/features/workouts/application/merged_exercises_provider.dart';
import 'package:herculex/features/workouts/data/exercise_ergonomics_repository.dart';
import 'package:herculex/features/workouts/data/media_sync_service.dart';
import 'package:herculex/features/workouts/data/micro_workouts_repository.dart';
import 'package:herculex/features/workouts/data/past_workouts_repository.dart';
import 'package:herculex/features/workouts/data/planned_session_resolver.dart';
import 'package:herculex/features/workouts/data/scheduled_workout_service.dart';
import 'package:herculex/features/workouts/data/template_snapshot_repository.dart';
import 'package:herculex/features/workouts/data/template_supersets_repository.dart';
import 'package:herculex/features/workouts/data/templates_repository.dart';
import 'package:herculex/features/workouts/data/wear_workout_sync_service.dart';
import 'package:herculex/features/workouts/data/workout_energy_service.dart';
import 'package:herculex/features/workouts/data/workouts_repository.dart';
import 'package:herculex/features/workouts/domain/active_workout_notification_target.dart';
import 'package:herculex/features/workouts/domain/effective_load.dart';
import 'package:herculex/features/workouts/domain/equipment_variants.dart';
import 'package:herculex/features/workouts/domain/session_summary.dart';
import 'package:herculex/features/workouts/domain/set_type.dart';
import 'package:herculex/features/workouts/domain/workout_energy_estimator.dart';

part 'workouts_providers/_planned_workout_preview.part.dart';
part 'workouts_providers/_wear_sync_controller.part.dart';

final mediaSyncServiceProvider = Provider<MediaSyncService>((ref) {
  final wearSync = ref.watch(wearSyncServiceProvider);
  final service = MediaSyncService(wearSync);
  ref.onDispose(() {
    service.stop();
  });
  return service;
});

final workoutsRepositoryProvider = Provider<WorkoutsRepository>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final clock = ref.watch(clockProvider);
  final energy = ref.watch(workoutEnergyServiceProvider);
  return WorkoutsRepository(
    db,
    clock,
    calorieEstimator: (session, end) async {
      final profile = ref.read(profileProvider).valueOrNull;
      return (await energy.estimate(
        session: session,
        endedAt: end,
        profile: profile,
      )).activeKcal;
    },
  );
});

final pastWorkoutsRepositoryProvider = Provider<PastWorkoutsRepository>(
  (ref) => PastWorkoutsRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(workoutsRepositoryProvider),
  ),
);

final workoutEnergyServiceProvider = Provider<WorkoutEnergyService>((ref) {
  return WorkoutEnergyService(
    ref.watch(appDatabaseProvider),
    ref.watch(clockProvider),
    ref.watch(healthServiceProvider),
  );
});

/// Updates when sets change and while recovery and between-set rest accrue
/// (for at most five minutes after each set).
/// The timer is disposed with the screen and never polls platform permissions.
final workoutEnergyProvider = FutureProvider.autoDispose
    .family<WorkoutEnergyEstimate, int>((ref, sessionId) async {
      // Register lifecycle cleanup synchronously: a session stream can finish
      // loading after its last widget has already unmounted.
      final timer = Timer(const Duration(seconds: 15), ref.invalidateSelf);
      ref.onDispose(timer.cancel);
      ref.onCancel(timer.cancel);
      ref.onResume(() {
        if (!timer.isActive) ref.invalidateSelf();
      });
      ref.watch(activeSessionStatsProvider(sessionId));
      final profile = ref.watch(profileProvider).valueOrNull;
      final service = ref.watch(workoutEnergyServiceProvider);
      final session = await ref.watch(workoutSessionProvider(sessionId).future);
      if (session.endedAt != null) timer.cancel();
      return service.estimate(session: session, profile: profile);
    });

final exerciseErgonomicsRepositoryProvider =
    FutureProvider<ExerciseErgonomicsRepository>((ref) async {
      final repo = ExerciseErgonomicsRepository();
      await repo.load();
      return repo;
    });

final wearWorkoutSyncServiceProvider = Provider<WearWorkoutSyncService>((ref) {
  final service = WearWorkoutSyncService(
    ref.watch(workoutsRepositoryProvider),
    ref.watch(wearSyncServiceProvider),
    ref.watch(appDatabaseProvider),
    ref,
  );
  ref.onDispose(service.dispose);
  return service;
});

final activeSessionProvider = StreamProvider<WorkoutSessionData?>((ref) {
  return ref.watch(workoutsRepositoryProvider).watchActiveSession();
});

final recentSessionsProvider = StreamProvider<List<WorkoutSessionData>>((ref) {
  return ref.watch(workoutsRepositoryProvider).watchRecentSessions();
});

final historySessionsProvider = StreamProvider<List<WorkoutSessionData>>((ref) {
  return ref.watch(workoutsRepositoryProvider).watchHistorySessions();
});

final completedSessionsProvider = StreamProvider<List<WorkoutSessionData>>((
  ref,
) {
  return ref.watch(workoutsRepositoryProvider).watchCompletedSessions();
});

final workoutSessionProvider = StreamProvider.family<WorkoutSessionData, int>((
  ref,
  sessionId,
) {
  return ref.watch(workoutsRepositoryProvider).watchSession(sessionId);
});

/// Live aggregate stats (total sets, completed sets, total tonnage) for an
/// active workout session in real-time.
class LiveWorkoutStats {
  final int totalSets;
  final int completedSets;
  final double totalTonnageKg;

  const LiveWorkoutStats({
    this.totalSets = 0,
    this.completedSets = 0,
    this.totalTonnageKg = 0.0,
  });
}

final activeSessionStatsProvider = StreamProvider.family<LiveWorkoutStats, int>(
  (ref, sessionId) {
    final db = ref.watch(appDatabaseProvider);
    final query = db.select(db.setEntries).join([
      drift.innerJoin(
        db.workoutExercises,
        db.workoutExercises.id.equalsExp(db.setEntries.workoutExerciseId),
      ),
      drift.innerJoin(
        db.exerciseCatalog,
        db.exerciseCatalog.id.equalsExp(db.workoutExercises.exerciseId),
      ),
    ])..where(db.workoutExercises.sessionId.equals(sessionId));

    return query.watch().map((rows) {
      int total = 0;
      int completed = 0;
      double tonnage = 0.0;

      for (final row in rows) {
        final set = row.readTable(db.setEntries);
        total++;
        if (set.isCompleted) {
          completed++;
        }
        final effectiveKg = EffectiveLoad.computeKg(
          weightKg:
              isMachineAssistedPullup(row.readTable(db.exerciseCatalog).slug)
              ? -set.weightKg
              : set.weightKg,
          bodyweightKg: set.bodyweightKg,
          includesBodyweight: set.bodyweightKg != null,
          chainsKg: set.chainsKg,
        );
        final setType = SetType.fromId(set.setType);
        final setTonnage = EffectiveLoad.tonnageKg(
          effectiveKg: effectiveKg,
          reps: set.reps,
          setType: setType,
        );
        if (set.isCompleted || (set.reps > 0 && set.weightKg > 0)) {
          tonnage += setTonnage;
        }
      }

      return LiveWorkoutStats(
        totalSets: total,
        completedSets: completed,
        totalTonnageKg: tonnage,
      );
    });
  },
);

/// Headline totals for a finished session, backing the finish screen and its
/// shareable card. Reads the same snapshot the analytics engines use, so the
/// tonnage here matches the dashboard rather than being recomputed naively.
final sessionSummaryProvider = FutureProvider.autoDispose
    .family<SessionSummary, int>((ref, sessionId) async {
      final snapshot = await ref.watch(trainingSnapshotProvider.future);
      final session = await ref.watch(workoutSessionProvider(sessionId).future);
      final weightFormat = ref.watch(weightFormatProvider);
      final evaluator = ref.watch(achievementEvaluatorProvider);

      final workoutName = (session.name?.trim().isNotEmpty ?? false)
          ? session.name!.trim()
          : 'Workout';

      final completedCount = snapshot.sets
          .map((s) => s.session.id)
          .toSet()
          .length;

      final achievements = evaluator.evaluateSessionSummaryAchievements(
        snapshot: snapshot,
        currentSessionId: sessionId,
        workoutName: workoutName,
        startedAt: session.startedAt,
        endedAt: session.endedAt ?? DateTime.now(),
        weightFormat: weightFormat,
        totalCompletedWorkouts: completedCount,
      );

      final profile = ref.watch(profileProvider).valueOrNull;

      final energy = session.caloriesBurned == null
          ? await ref
                .watch(workoutEnergyServiceProvider)
                .estimate(session: session, profile: profile)
          : null;

      return SessionSummary.fromSnapshot(
        snapshot: snapshot,
        sessionId: sessionId,
        name: workoutName,
        icon: session.icon,
        startedAt: session.startedAt,
        endedAt: session.endedAt,
        achievements: achievements,
        photoPath: session.photoPath,
        savedCalories: session.caloriesBurned,
        userWeightKg: profile?.weightKg,
        energyEstimate: energy,
      );
    });

class ExerciseCatalogFilter {
  final String? query;
  final String? category;
  const ExerciseCatalogFilter({this.query, this.category});

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ExerciseCatalogFilter &&
          runtimeType == other.runtimeType &&
          query == other.query &&
          category == other.category;

  @override
  int get hashCode => query.hashCode ^ category.hashCode;
}

/// The one Drift subscription over the exercise catalog. Everything that needs
/// exercises derives from this, so the table is read once rather than once per
/// filter combination.
final exerciseCatalogSnapshotProvider = StreamProvider<ExerciseCatalogSnapshot>(
  (ref) => ref.watch(workoutsRepositoryProvider).watchExerciseCatalog(),
);

/// Facet-filtered catalog view. Kept non-autoDispose because every caller uses
/// the same `const ExerciseCatalogFilter()`, so this is a single cached
/// instance — and the wear-sync provider holds a long-lived listener on it.
/// Free-text queries belong on [exerciseSearchProvider] instead.
final exerciseCatalogProvider =
    Provider.family<
      AsyncValue<List<ExerciseCatalogData>>,
      ExerciseCatalogFilter
    >((ref, filter) {
      return ref
          .watch(exerciseCatalogSnapshotProvider)
          .whenData(
            (snapshot) =>
                snapshot.select(query: filter.query, category: filter.category),
          );
    });

/// Relevance-ranked search for the exercise picker.
///
/// autoDispose because this is keyed on the live query string — one instance
/// per keystroke, all of which must be released. It ranks the already-cached
/// snapshot in memory, so a keystroke costs no database work.
final exerciseSearchProvider = Provider.autoDispose
    .family<AsyncValue<List<ExerciseCatalogData>>, ExerciseCatalogFilter>((
      ref,
      filter,
    ) {
      final recentIds =
          ref.watch(recentExerciseIdsProvider).asData?.value ?? const <int>{};
      final merged = ref.watch(mergedExercisesProvider);
      return ref
          .watch(exerciseCatalogSnapshotProvider)
          .whenData(
            (snapshot) => snapshot
                .select(
                  query: filter.query,
                  category: filter.category,
                  recentIds: recentIds,
                )
                // Folded into a catalogue exercise: that one shows.
                .where((e) => !merged.isHidden(e.syncUuid))
                .toList(),
          );
    });

final sessionExercisesProvider =
    StreamProvider.family<List<WorkoutExerciseData>, int>((ref, sessionId) {
      return ref
          .watch(workoutsRepositoryProvider)
          .watchSessionExercises(sessionId);
    });

final setsForWorkoutExerciseProvider =
    StreamProvider.family<List<SetEntryData>, int>((ref, workoutExerciseId) {
      return ref
          .watch(workoutsRepositoryProvider)
          .watchSetsForWorkoutExercise(workoutExerciseId);
    });

final workoutExerciseSetsProvider = setsForWorkoutExerciseProvider;

/// (exerciseId) → [last completed working sets from prior session]
final lastPerformanceProvider =
    FutureProvider.family<LastPerformanceSnapshot?, int>((
      ref,
      exerciseId,
    ) async {
      ref.watch(recentSessionsProvider);
      return ref
          .watch(workoutsRepositoryProvider)
          .lastPerformanceSnapshotFor(exerciseId);
    });

/// Key for looking up last performance scoped strictly to one equipment variant
/// (e.g. `bodyweight` vs `weighted`), so weighted sets never bleed into
/// bodyweight AMRAP history or vice versa.
typedef ExerciseVariantKey = ({int exerciseId, String? equipmentVariant});

final lastPerformanceForVariantProvider =
    FutureProvider.family<LastPerformanceSnapshot?, ExerciseVariantKey>((
      ref,
      key,
    ) async {
      ref.watch(recentSessionsProvider);
      return ref
          .watch(workoutsRepositoryProvider)
          .lastPerformanceSnapshotFor(
            key.exerciseId,
            equipmentVariant: key.equipmentVariant,
          );
    });

final recentExerciseIdsProvider = FutureProvider<Set<int>>((ref) async {
  return ref.watch(workoutsRepositoryProvider).getRecentExerciseIds();
});

final exerciseUsageCountsProvider = FutureProvider<Map<int, int>>((ref) async {
  return ref.watch(workoutsRepositoryProvider).getExerciseUsageCounts();
});

final templatesRepositoryProvider = Provider<TemplatesRepository>((ref) {
  return TemplatesRepository(ref.watch(appDatabaseProvider));
});

final templateSupersetsRepositoryProvider =
    Provider<TemplateSupersetsRepository>((ref) {
      return TemplateSupersetsRepository(ref.watch(appDatabaseProvider));
    });

final templateSnapshotRepositoryProvider = Provider<TemplateSnapshotRepository>(
  (ref) => TemplateSnapshotRepository(ref.watch(appDatabaseProvider)),
);

final workoutFoldersProvider = StreamProvider<List<WorkoutFolderData>>((ref) {
  return ref.watch(templatesRepositoryProvider).watchFolders();
});

final workoutTemplatesProvider =
    StreamProvider.family<List<WorkoutTemplateData>, int?>((ref, folderId) {
      return ref
          .watch(templatesRepositoryProvider)
          .watchTemplates(folderId: folderId);
    });

final templateExercisesProvider =
    StreamProvider.family<List<TemplateExerciseData>, int>((ref, templateId) {
      return ref
          .watch(templatesRepositoryProvider)
          .watchTemplateExercises(templateId);
    });

final templateExerciseSetsProvider =
    StreamProvider.family<List<TemplateSetData>, int>((
      ref,
      templateExerciseId,
    ) {
      return ref
          .watch(templatesRepositoryProvider)
          .watchTemplateSets(templateExerciseId);
    });

// ── V2 logging foundation (Phase 2) ──────────────────────────────────────────

/// Classic vs. Dynamic full-screen workout mode (§14). Session-scoped UI state.
final dynamicWorkoutModeProvider = StateProvider<bool>((_) => false);

final gymsProvider = StreamProvider<List<GymData>>((ref) {
  return ref.watch(gymsRepositoryProvider).watchGyms();
});

final gymEquipmentProvider = StreamProvider.family<List<GymEquipmentData>, int>(
  (ref, gymId) {
    return ref.watch(gymsRepositoryProvider).watchEquipment(gymId);
  },
);

final accessoriesProvider = StreamProvider<List<AccessoryData>>((ref) {
  return ref.watch(accessoriesRepositoryProvider).watchAccessories();
});

final bandsProvider = StreamProvider<List<BandData>>((ref) {
  return ref.watch(accessoriesRepositoryProvider).watchBands();
});

final setAccessoriesProvider =
    StreamProvider.family<List<SetAccessoryData>, int>((ref, setEntryId) {
      return ref
          .watch(accessoriesRepositoryProvider)
          .watchSetAccessories(setEntryId);
    });

final setBandsProvider = StreamProvider.family<List<SetBandData>, int>((
  ref,
  setEntryId,
) {
  return ref.watch(accessoriesRepositoryProvider).watchSetBands(setEntryId);
});

/// Latest logged bodyweight — snapshotted onto weighted-bodyweight sets (§9).
final latestBodyweightProvider = FutureProvider<double?>((ref) {
  return ref.watch(measurementsRepositoryProvider).latestBodyweightKg();
});

final microWorkoutsRepositoryProvider = Provider<MicroWorkoutsRepository>((
  ref,
) {
  return MicroWorkoutsRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(clockProvider),
  );
});

/// Active micro workouts with today's completion counts (§20).
final microWorkoutsTodayProvider = StreamProvider<List<MicroWorkoutStatus>>((
  ref,
) {
  return ref.watch(microWorkoutsRepositoryProvider).watchTodayStatus();
});

/// All micro workouts (including paused) with status.
final microWorkoutsAllProvider = StreamProvider<List<MicroWorkoutStatus>>((
  ref,
) {
  return ref.watch(microWorkoutsRepositoryProvider).watchAllStatus();
});

/// 7-day streak and weekly completion stats.
final microWorkoutsWeeklyStatsProvider =
    StreamProvider<MicroWorkoutWeeklyStats>((ref) {
      return ref.watch(microWorkoutsRepositoryProvider).watchWeeklyStats();
    });

/// Today's logged completion sessions for micro workouts.
final microWorkoutsTodayLogsProvider =
    StreamProvider<List<MicroWorkoutLogEntry>>((ref) {
      return ref.watch(microWorkoutsRepositoryProvider).watchTodayLogs();
    });

/// Per-exercise progression override row (§16). Null = no override set.
final exerciseProgressionProvider =
    FutureProvider.family<ExerciseProgressionData?, int>((ref, exerciseId) {
      return ref
          .watch(exerciseProgressionsRepositoryProvider)
          .forExercise(exerciseId);
    });

/// Reactive stream provider for the active workout notification / surface target.
/// Tracks the workout exercise the user is currently viewing/interacting with
/// (e.g. swiped to in Dynamic mode) so the in-app banner and system
/// notification stay in sync before the first set on that exercise is checked.
final activeWorkoutFocusedExerciseIdProvider = StateProvider<int?>(
  (ref) => null,
);

final activeWorkoutNotificationTargetProvider =
    StreamProvider.family<ActiveWorkoutNotificationTarget?, int>((
      ref,
      sessionId,
    ) {
      final focusedId = ref.watch(activeWorkoutFocusedExerciseIdProvider);
      return ref
          .watch(workoutsRepositoryProvider)
          .watchActiveNotificationTargetForSession(
            sessionId,
            focusedWorkoutExerciseId: focusedId,
          );
    });

/// Emits whenever a scheduled workout is added, moved, started or finished, so
/// the watch hears about today's workout without waiting for a template edit.
final scheduleChangesProvider = StreamProvider<List<ScheduledWorkoutData>>((
  ref,
) {
  final db = ref.watch(appDatabaseProvider);
  return db.select(db.scheduledWorkouts).watch();
});

/// True when any numeric or text input field in an active workout has focus.
final workoutInputFocusedProvider = StateProvider<bool>((ref) => false);
