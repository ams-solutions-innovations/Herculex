import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/features/analytics/data/analytics_repository.dart';
import 'package:herculex/features/analytics/domain/balance_analyzer.dart';
import 'package:herculex/features/analytics/domain/biometric_correlations.dart';
import 'package:herculex/features/analytics/domain/cns_trends.dart';
import 'package:herculex/features/analytics/domain/insights_week_summary.dart';
import 'package:herculex/features/analytics/domain/muscle_recovery_v3.dart';
import 'package:herculex/features/analytics/domain/training_snapshot.dart';
import 'package:herculex/features/analytics/domain/variant_performance.dart';
import 'package:herculex/features/analytics/domain/weekly_muscle_volume.dart';
import 'package:herculex/features/health/application/health_providers.dart';
import 'package:herculex/features/settings/application/first_weekday_provider.dart';
import 'package:herculex/features/workouts/application/own_one_rep_max_provider.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/services/platform/widget_sync_service.dart';

final analyticsRepositoryProvider = Provider<AnalyticsRepository>((ref) {
  return AnalyticsRepository(ref.watch(appDatabaseProvider));
});

final weeklyTonnageProvider = FutureProvider<List<WeeklyTonnage>>((ref) {
  return ref.watch(analyticsRepositoryProvider).weeklyTonnage();
});

final topOneRmsProvider = FutureProvider<List<OneRmProjection>>((ref) {
  return ref
      .watch(analyticsRepositoryProvider)
      .topOneRms(own: ref.watch(ownOneRepMaxesProvider));
});

/// Every exercise's 1RM, for the Personal Records page.
final allOneRmsProvider = FutureProvider<List<OneRmProjection>>((ref) {
  return ref
      .watch(analyticsRepositoryProvider)
      .topOneRms(limit: 1000, own: ref.watch(ownOneRepMaxesProvider));
});

/// The same, from logged sets only: what gym buddies are compared on.
final loggedOneRmsProvider = FutureProvider<List<OneRmProjection>>((ref) {
  return ref.watch(analyticsRepositoryProvider).topOneRms(limit: 1000);
});

/// This week's total tonnage plus the per-muscle-group breakdown behind the
/// "Total Volume This Week" dashboard drop-down.
final weeklyMuscleVolumeProvider = FutureProvider<WeeklyMuscleVolume>((
  ref,
) async {
  final snapshot = await ref.watch(trainingSnapshotProvider.future);
  return WeeklyMuscleVolume.compute(
    snapshot: snapshot,
    asOf: ref.watch(clockProvider).now(),
  );
});

final pushPullBalanceProvider = FutureProvider<BalanceResult>((ref) async {
  final snapshot = await ref.watch(trainingSnapshotProvider.future);
  return BalanceAnalyzer.summary(sets: snapshot.sets);
});

final sleepVsRpeProvider = FutureProvider<BiometricCorrelationResult>((
  ref,
) async {
  final db = ref.watch(appDatabaseProvider);
  final healthSamples = await db.select(db.healthSamples).get();
  final snapshot = await ref.watch(trainingSnapshotProvider.future);

  return BiometricCorrelations.sleepVsRpe(
    healthSamples: healthSamples,
    resolvedSets: snapshot.sets,
  );
});

// ── V2 Phase 3: effective-load engines ──────────────────────────────────────

/// Shared resolved-set snapshot feeding recovery v3, CNS trends, and PR
/// breakdowns, so all engines read identical effective-load numbers (§23).
final trainingSnapshotProvider = FutureProvider<TrainingSnapshot>((ref) async {
  // Watch recent sessions so the snapshot invalidates and reloads when
  // workouts are completed or modified (fixes cache invalidation issue).
  ref.watch(recentSessionsProvider);
  return TrainingSnapshot.load(ref.watch(appDatabaseProvider));
});

/// Granular 19-muscle-group recovery (§2).
final recoveryV3Provider = FutureProvider<List<MuscleGroupRecovery>>((
  ref,
) async {
  final snapshot = await ref.watch(trainingSnapshotProvider.future);
  final externalWorkouts = await ref.watch(externalWorkoutsProvider.future);
  final historyDays = await ref.watch(daysOfStepHistoryProvider.future);

  return MuscleRecoveryV3.compute(
    snapshot: snapshot,
    externalWorkouts: externalWorkouts,
    asOf: DateTime.now(),
    daysOfHealthHistory: historyDays,
  );
});

final recoveryWarningsProvider = FutureProvider<List<RecoveryWarning>>((
  ref,
) async {
  final results = await ref.watch(recoveryV3Provider.future);
  return MuscleRecoveryV3.warnings(results);
});

/// CNS dashboard data: daily series, current gauge, deload trigger (§3).
final cnsTrendsProvider = FutureProvider<CnsTrendsResult>((ref) async {
  final snapshot = await ref.watch(trainingSnapshotProvider.future);
  return CnsTrends.compute(snapshot: snapshot, asOf: DateTime.now());
});

/// Headline numbers for the top of Insights.
final insightsWeekSummaryProvider = FutureProvider<InsightsWeekSummary>((
  ref,
) async {
  final snapshot = await ref.watch(trainingSnapshotProvider.future);
  final cns = await ref.watch(cnsTrendsProvider.future);
  final recovery = await ref.watch(recoveryV3Provider.future);
  return InsightsWeekSummary.compute(
    snapshot: snapshot,
    cns: cns,
    recovery: recovery,
    now: ref.watch(clockProvider).now(),
    firstWeekday: ref.watch(firstWeekdayProvider),
  );
});

/// (exerciseId) → PRs per equipment variant (§1).
final equipmentPerformanceProvider =
    FutureProvider.family<List<PerformanceRecord>, int>((
      ref,
      exerciseId,
    ) async {
      final snapshot = await ref.watch(trainingSnapshotProvider.future);
      return VariantPerformance.byEquipment(snapshot, exerciseId);
    });

/// (exerciseId) → PRs per accessory combination (§5).
final accessoryPerformanceProvider =
    FutureProvider.family<List<PerformanceRecord>, int>((
      ref,
      exerciseId,
    ) async {
      final snapshot = await ref.watch(trainingSnapshotProvider.future);
      return VariantPerformance.byAccessoryCombo(snapshot, exerciseId);
    });

final hrVsTonnageProvider = FutureProvider<BiometricCorrelationResult>((
  ref,
) async {
  final db = ref.watch(appDatabaseProvider);
  final healthSamples = await db.select(db.healthSamples).get();
  final snapshot = await ref.watch(trainingSnapshotProvider.future);

  return BiometricCorrelations.restingHrVsTonnage(
    healthSamples: healthSamples,
    resolvedSets: snapshot.sets,
  );
});

/// Analytics-side [WidgetSyncService].
///
/// A separate instance from nutrition's `widgetSyncServiceProvider` — the
/// service is stateless (it only forwards over a MethodChannel), and keeping a
/// local provider avoids an analytics → nutrition dependency.
final _analyticsWidgetSyncProvider = Provider<WidgetSyncService>((ref) {
  return WidgetSyncService(clock: ref.watch(clockProvider));
});

/// Pushes CNS readiness data to the CNS Load home-screen widget whenever
/// [cnsTrendsProvider] emits new data.
final widgetCnsSyncControllerProvider = Provider<void>((ref) {
  final widgetSync = ref.watch(_analyticsWidgetSyncProvider);
  ref.listen<AsyncValue<CnsTrendsResult>>(cnsTrendsProvider, (_, next) async {
    if (!next.hasValue) return;
    final t = next.value!;
    await widgetSync.syncCns(
      readinessPct: (t.readiness * 100).round(),
      status: t.status,
    );
  }, fireImmediately: true);
});

/// Pushes the average recovery score and the two most fatigued muscle groups
/// to the Recovery home-screen widget whenever [recoveryV3Provider] emits.
final widgetRecoverySyncControllerProvider = Provider<void>((ref) {
  final widgetSync = ref.watch(_analyticsWidgetSyncProvider);
  ref.listen<AsyncValue<List<MuscleGroupRecovery>>>(recoveryV3Provider, (
    _,
    next,
  ) async {
    if (!next.hasValue) return;
    final groups = next.value!;
    if (groups.isEmpty) {
      await widgetSync.syncRecovery(scorePct: -1);
      return;
    }
    final avg =
        groups.fold(0.0, (sum, g) => sum + g.recoveryScore) / groups.length;
    final worst = [...groups]
      ..sort((a, b) => a.recoveryScore.compareTo(b.recoveryScore));
    await widgetSync.syncRecovery(
      scorePct: avg.round(),
      muscles: [for (final g in worst.take(2)) (g.muscle, g.recoveryScore)],
    );
  }, fireImmediately: true);
});
