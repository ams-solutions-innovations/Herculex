import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/notifications/in_app_notification_controller.dart';
import 'package:herculex/core/notifications/in_app_notification_model.dart';
import 'package:herculex/core/utils/units.dart';
import 'package:herculex/features/analytics/application/analytics_providers.dart';
import 'package:herculex/features/analytics/domain/training_snapshot.dart';
import 'package:herculex/features/gamification/data/level_band_repository.dart';
import 'package:herculex/features/gamification/data/xp_ledger_repository.dart';
import 'package:herculex/features/gamification/domain/achievement_evaluator.dart';
import 'package:herculex/features/gamification/domain/fun_facts/fun_fact_generator.dart';
import 'package:herculex/features/gamification/domain/level_progress.dart';
import 'package:herculex/features/gamification/domain/lift_best_extractor.dart';
import 'package:herculex/features/gamification/domain/strength_percentiles.dart';
import 'package:herculex/features/gamification/domain/strength_tier_evaluator.dart';
import 'package:herculex/features/gamification/domain/workout_xp_evaluator.dart';
import 'package:herculex/features/nutrition/application/nutrition_providers.dart';
import 'package:herculex/features/workouts/application/workout_options_providers.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/features/workouts/domain/set_type.dart';

final achievementEvaluatorProvider = Provider<AchievementEvaluator>((ref) {
  return const AchievementEvaluator();
});

final xpLedgerRepositoryProvider = Provider<XpLedgerRepository>((ref) {
  final repository = XpLedgerRepository(ref.watch(sharedPreferencesProvider));
  ref.onDispose(repository.dispose);
  return repository;
});

final levelBandRepositoryProvider = Provider<LevelBandRepository>((ref) {
  return LevelBandRepository(ref.watch(sharedPreferencesProvider));
});

/// Where the user's benchmark lifts place them, from logged sets plus the
/// onboarding strength check. Works without a program: any logged squat,
/// pull-up, etc. counts.
final strengthAssessmentProvider = FutureProvider<StrengthAssessment>((
  ref,
) async {
  final snapshot = await ref.watch(trainingSnapshotProvider.future);
  final profile = await ref.watch(profileProvider.future);
  final bests = const LiftBestExtractor().extract(
    samples: snapshot.sets.map(LiftSetSample.fromResolved).nonNulls,
    profileBodyweightKg: profile?.weightKg,
    survey: profile?.strengthSurvey,
  );
  return const StrengthTierEvaluator().evaluate(
    bests: bests,
    sex: profile?.sex,
  );
});

/// "Top X %" per logged benchmark lift, best first.
final strengthPercentilesProvider = FutureProvider<List<LiftPercentile>>((
  ref,
) async {
  final assessment = await ref.watch(strengthAssessmentProvider.future);
  return StrengthPercentiles.evaluate(assessment);
});

/// One real-world comparison for the profile ("today you squatted 3 cars"),
/// or null when nothing is worth saying yet.
final funFactProvider = FutureProvider<FunFact?>((ref) async {
  final snapshot = await ref.watch(trainingSnapshotProvider.future);
  final clock = ref.watch(clockProvider);
  return const FunFactGenerator().generate(
    snapshot: snapshot,
    asOf: clock.now(),
  );
});

final levelProgressProvider = StreamProvider<LevelProgress>((ref) async* {
  final ledger = ref.watch(xpLedgerRepositoryProvider);
  final bands = ref.watch(levelBandRepositoryProvider);
  final clock = ref.watch(clockProvider);
  final completedSessionsAsync = ref.watch(completedSessionsProvider);
  final snapshotAsync = ref.watch(trainingSnapshotProvider);
  final profile = ref.watch(profileProvider).valueOrNull;
  final strengthFuture = ref.watch(strengthAssessmentProvider.future);

  final sessions = completedSessionsAsync.valueOrNull;
  if (sessions != null && sessions.isNotEmpty) {
    final snapshot = snapshotAsync.valueOrNull;
    await ledger.reconcileWithSessions(
      sessions: sessions,
      snapshot: snapshot,
      bodyweightKg: profile?.weightKg,
    );
  }

  StrengthAssessment strength;
  try {
    strength = await strengthFuture;
  } catch (_) {
    // A failed snapshot keeps the stored band rather than blanking the rank.
    strength = StrengthAssessment.empty;
  }

  final activeIds = sessions?.map((s) => s.id).toList();
  Future<LevelProgress> resolve() async {
    final xp = ledger.getProgressForActiveSessions(activeIds);
    final entry = await bands.promoteIfHigher(
      band: strength.tier,
      totalXp: xp.totalXp,
      at: clock.now(),
    );
    return LevelProgress(
      band: entry.band,
      xpInBand: math.max(0, xp.totalXp - entry.xpAtEntry),
      totalXp: xp.totalXp,
      completedWorkouts: xp.completedWorkouts,
    );
  }

  yield await resolve();
  await for (final _ in ledger.watch().skip(1)) {
    yield await resolve();
  }
});

final xpLedgerEntriesProvider = Provider<List<XpLedgerEntry>>((ref) {
  ref.watch(levelProgressProvider);
  return ref.watch(xpLedgerRepositoryProvider).entries;
});

/// Service / helper that connects database snapshot, evaluator, and in-app
/// notification controller together.
class GamificationService {
  final Ref _ref;

  /// Semantic dedupe keys already announced in an active session so unchecking
  /// and re-checking the same set does not replay the same PR pill.
  final Map<int, Set<String>> _announcedKeysBySession = {};

  /// Numbers the batches of records, one batch per finished set.
  int _batches = 0;

  GamificationService(this._ref);

  /// Loads the freshly saved set and current session from the database,
  /// evaluates PRs against historical + earlier in-session sets, and dispatches
  /// any newly earned in-app / watch notifications.
  Future<void> onSetCompletedById(int setId) async {
    try {
      final db = _ref.read(appDatabaseProvider);
      final setRow = await (db.select(
        db.setEntries,
      )..where((t) => t.id.equals(setId))).getSingleOrNull();
      if (setRow == null || !setRow.isCompleted || setRow.isWarmup) return;

      final weRow = await (db.select(
        db.workoutExercises,
      )..where((t) => t.id.equals(setRow.workoutExerciseId))).getSingleOrNull();
      if (weRow == null) return;

      final sessionId = weRow.sessionId;
      final currentSessionSnapshot = await TrainingSnapshot.load(
        db,
        sessionId: sessionId,
      );
      ResolvedSet? currentSet;
      for (final rs in currentSessionSnapshot.sets) {
        if (rs.set.id == setId) {
          currentSet = rs;
          break;
        }
      }
      if (currentSet == null || !currentSet.metric.isRepBased) return;

      final historicalSnapshot =
          _ref.read(trainingSnapshotProvider).valueOrNull ??
          await TrainingSnapshot.load(db);
      final mergedSnapshot = TrainingSnapshot(
        sets: [
          ...historicalSnapshot.sets.where((rs) => rs.session.id != sessionId),
          ...currentSessionSnapshot.sets.where((rs) => rs.set.id != setId),
        ],
        exerciseMuscles: historicalSnapshot.exerciseMuscles,
      );

      final weightFormat = _ref.read(weightFormatProvider);
      final evaluator = _ref.read(achievementEvaluatorProvider);
      final items = evaluator.evaluateCompletedSet(
        snapshot: mergedSnapshot,
        currentSessionId: sessionId,
        currentSetId: setId,
        exerciseId: currentSet.exercise.id,
        exerciseName: currentSet.exercise.name,
        primaryMuscle: currentSet.exercise.primaryMuscle,
        effectiveKg: currentSet.effectiveKg,
        weightKg: currentSet.set.weightKg,
        reps: currentSet.countedReps,
        accessoryNames: currentSet.accessoryNames,
        equipmentVariant: currentSet.equipmentVariant,
        setType: currentSet.setType,
        weightFormat: weightFormat,
      );

      _dispatchNewAchievements(
        sessionId: sessionId,
        exerciseId: currentSet.exercise.id,
        items: items,
      );
    } catch (_) {
      // Non-critical background gamification evaluation — silently ignore errors.
    }
  }

  /// Check a completed set and dispatch any earned in-app achievement notifications.
  Future<void> onSetCompleted({
    required int sessionId,
    required int exerciseId,
    required String exerciseName,
    required String primaryMuscle,
    required double effectiveKg,
    required double weightKg,
    required int reps,
    required List<String> accessoryNames,
    required String equipmentVariant,
    required SetType setType,
  }) async {
    try {
      final snapshot = await _ref.read(trainingSnapshotProvider.future);
      final weightFormat = _ref.read(weightFormatProvider);
      final evaluator = _ref.read(achievementEvaluatorProvider);

      final items = evaluator.evaluateCompletedSet(
        snapshot: snapshot,
        currentSessionId: sessionId,
        exerciseId: exerciseId,
        exerciseName: exerciseName,
        primaryMuscle: primaryMuscle,
        effectiveKg: effectiveKg,
        weightKg: weightKg,
        reps: reps,
        accessoryNames: accessoryNames,
        equipmentVariant: equipmentVariant,
        setType: setType,
        weightFormat: weightFormat,
      );

      _dispatchNewAchievements(
        sessionId: sessionId,
        exerciseId: exerciseId,
        items: items,
      );
    } catch (_) {
      // Non-critical background gamification evaluation — silently ignore errors.
    }
  }

  void _dispatchNewAchievements({
    required int sessionId,
    required int exerciseId,
    required List<InAppNotificationItem> items,
  }) {
    if (items.isEmpty) return;
    // Settings → Workouts → Live PR alert. Nothing is marked announced while
    // it is off, so switching it back on announces the next PR normally.
    if (!_ref.read(livePrAlertProvider)) return;
    if (_announcedKeysBySession.length > 4 &&
        !_announcedKeysBySession.containsKey(sessionId)) {
      _announcedKeysBySession.clear();
    }
    final announced = _announcedKeysBySession.putIfAbsent(
      sessionId,
      () => <String>{},
    );
    final notifier = _ref.read(inAppNotificationControllerProvider.notifier);
    final wearSync = _ref.read(wearSyncServiceProvider);
    final group = 'set-records-${++_batches}';
    for (final item in items) {
      final key = _dedupeKey(exerciseId, item);
      if (!announced.add(key)) continue;
      notifier.show(item.inGroup(group));
      wearSync.sendAchievementNotification(item);
    }
  }

  String _dedupeKey(int exerciseId, InAppNotificationItem item) {
    return switch (item.type) {
      AchievementType.exerciseTonnagePr => 'tonnage:$exerciseId',
      AchievementType.weightPr =>
        'weight:$exerciseId:${item.badgeText}:${item.value}',
      AchievementType.repPr => 'rep:$exerciseId:${item.valueText}',
      AchievementType.accessoryPr =>
        'acc:$exerciseId:${item.badgeText}:${item.value}',
      _ => '${item.type.name}:$exerciseId:${item.valueText}',
    };
  }

  /// Check a finished workout session and return unlocked achievements (for share card / summary).
  Future<List<InAppNotificationItem>> onWorkoutFinished({
    required int sessionId,
    required String workoutName,
    required DateTime startedAt,
    required DateTime endedAt,
    required int totalCompletedWorkouts,
  }) async {
    try {
      final snapshot = await _ref.read(trainingSnapshotProvider.future);
      final profile = _ref.read(profileProvider).valueOrNull;
      final ledger = _ref.read(xpLedgerRepositoryProvider);
      final evaluator = const WorkoutXpEvaluator();
      final sessionSets = snapshot.sets
          .where((set) => set.session.id == sessionId)
          .toList();
      final award = evaluator.evaluate(
        sessionSets: sessionSets,
        bodyweightKg: profile?.weightKg,
        previousEntries: ledger.entries,
        completedAt: endedAt,
      );
      await ledger.record(
        id: 'workout:$sessionId',
        awardedAt: endedAt,
        award: award,
      );
      final weightFormat = _ref.read(weightFormatProvider);
      final achievementEvaluator = _ref.read(achievementEvaluatorProvider);

      return achievementEvaluator.evaluateSessionSummaryAchievements(
        snapshot: snapshot,
        currentSessionId: sessionId,
        workoutName: workoutName,
        startedAt: startedAt,
        endedAt: endedAt,
        weightFormat: weightFormat,
        totalCompletedWorkouts: totalCompletedWorkouts,
      );
    } catch (_) {
      return const [];
    }
  }

  /// Post a test notification for developer / UI preview.
  void triggerDemoNotification(AchievementType type) {
    final notifier = _ref.read(inAppNotificationControllerProvider.notifier);
    switch (type) {
      case AchievementType.weightPr:
        notifier.show(
          InAppNotificationItem.weightPr(
            exerciseName: 'Bench Press',
            weightFormatted: '140 kg',
            diffFormatted: '5 kg',
          ),
        );
        break;
      case AchievementType.repPr:
        notifier.show(
          InAppNotificationItem.repPr(
            exerciseName: 'Incline Dumbbell Press',
            reps: 12,
            weightFormatted: '42 kg',
            previousReps: 10,
          ),
        );
        break;
      case AchievementType.exerciseTonnagePr:
        notifier.show(
          InAppNotificationItem.exerciseTonnagePr(
            exerciseName: 'Barbell Squat',
            volumeFormatted: '5,200 kg',
            diffFormatted: '450 kg',
          ),
        );
        break;
      case AchievementType.muscleGroupVolumePr:
        notifier.show(
          InAppNotificationItem.muscleGroupVolumePr(
            muscleGroup: 'Chest',
            volumeFormatted: '6,400 kg',
            diffFormatted: '800 kg',
          ),
        );
        break;
      case AchievementType.accessoryPr:
        notifier.show(
          InAppNotificationItem.accessoryPr(
            exerciseName: 'Deadlift',
            accessoryLabel: 'Raw (No Belt)',
            weightFormatted: '210 kg',
          ),
        );
        break;
      case AchievementType.workoutTonnagePr:
        notifier.show(
          InAppNotificationItem.workoutTonnagePr(
            workoutName: 'Push Day Hypertrophy',
            tonnageFormatted: '18.4 t',
            diffFormatted: '1.2 t',
          ),
        );
        break;
      case AchievementType.longestWorkout:
        notifier.show(
          InAppNotificationItem.longestWorkout(
            workoutName: 'Full Body Endurance',
            durationFormatted: '1h 45m',
          ),
        );
        break;
      case AchievementType.longestFast:
        notifier.show(
          InAppNotificationItem.longestFast(
            durationFormatted: '24h 30m',
            previousBestFormatted: '18h 00m',
          ),
        );
        break;
      case AchievementType.fastingTarget:
        notifier.show(
          InAppNotificationItem.fastingTarget(
            planName: '16:8 Intermittent Fast',
            durationFormatted: '16h 05m',
          ),
        );
        break;
      case AchievementType.workoutMilestone:
        notifier.show(InAppNotificationItem.workoutMilestone(count: 50));
        break;
      case AchievementType.proteinGoal:
        notifier.show(
          InAppNotificationItem.proteinGoal(
            currentGrams: 185,
            targetGrams: 180,
          ),
        );
        break;
      default:
        notifier.show(
          InAppNotificationItem.weightPr(
            exerciseName: 'Overhead Press',
            weightFormatted: '85 kg',
            diffFormatted: '2.5 kg',
          ),
        );
    }
  }
}

final gamificationServiceProvider = Provider<GamificationService>((ref) {
  return GamificationService(ref);
});
