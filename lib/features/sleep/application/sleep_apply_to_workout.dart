import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/features/dashboard/application/dashboard_providers.dart';
import 'package:herculex/features/programs/application/programs_providers.dart';
import 'package:herculex/features/programs/data/weekly_adaptation_repository.dart';
import 'package:herculex/features/programs/domain/recovery_adjustment.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/sleep/domain/sleep_weightlifting_impact.dart';
import 'package:herculex/features/workouts/data/scheduled_workout_service.dart';

/// The sessions of the sleep day, live. At 00:30 that is still the evening's
/// date, the same day the Sleep page is on; the Home launcher keeps the
/// calendar's.
final sleepDayWorkoutsProvider =
    StreamProvider.autoDispose<List<TodaysScheduledWorkout>>((ref) {
      final day = ref.watch(sleepDayProvider.select((d) => d.date));
      return ref
          .watch(scheduledWorkoutServiceProvider)
          .watchWorkoutsForDay(day);
    });

/// The session the Sleep page means by "today's": the sleep day's main one.
final sleepDayWorkoutProvider =
    FutureProvider.autoDispose<TodaysScheduledWorkout?>(
      (ref) => ref
          .watch(sleepDayWorkoutsProvider.future)
          .then(ScheduledWorkoutService.primaryWorkout),
    );

/// The sleep day's session as the Sleep page's Apply button sees it: its
/// working sets, whether it can still change, and whether an adjustment is
/// already in force. Null when nothing is scheduled that day, or the session
/// belongs to no program.
final sleepWorkoutAdjustmentProvider =
    FutureProvider.autoDispose<RecoveryAdjustmentState?>((ref) async {
      final today = await ref.watch(sleepDayWorkoutProvider.future);
      if (today == null) return null;
      return ref
          .watch(weeklyAdaptationRepositoryProvider)
          .recoveryAdjustmentState(today.schedule.id);
    });

/// What Apply would do to today's session, shown before anything is written.
class SleepApplyPreview {
  const SleepApplyPreview({
    required this.proposal,
    required this.changes,
    required this.before,
    required this.after,
  });

  final StoredAdaptationProposal proposal;

  /// The exercises that lose sets, with their counts before and after.
  final List<AdaptationRowChange> changes;

  /// Working sets in the whole session, before and after.
  final int before;
  final int after;

  String get reason => proposal.proposal.reason;
}

/// Previews, applies and takes back the lighter session. It reuses the
/// recovery adjustment the start-workout offer already writes: one scheduled
/// session changes, the program and its templates never do.
class SleepApplyController {
  const SleepApplyController(this._ref);

  final Ref _ref;

  WeeklyAdaptationRepository get _repository =>
      _ref.read(weeklyAdaptationRepositoryProvider);

  /// The change for [state]'s session, or null when there is nothing to trim
  /// (too few sets, or the adjustment is already in force).
  Future<SleepApplyPreview?> preview(
    SleepWeightliftingImpact impact,
    RecoveryAdjustmentState state,
  ) async {
    if (!impact.offersLighterSession || !state.canAdjust || state.isApplied) {
      return null;
    }
    final proposal = await _repository.proposeForLowRecovery(
      state.scheduleId,
      volumeFactor: impact.volumeFactor,
      reason: impact.headline,
    );
    if (proposal == null) return null;
    final changes = await _repository.rowChanges(proposal);
    if (changes.isEmpty) return null;
    final saved = changes.fold<int>(0, (n, c) => n + c.before - c.after);
    return SleepApplyPreview(
      proposal: proposal,
      changes: changes,
      before: state.workingSets,
      after: state.workingSets - saved,
    );
  }

  Future<void> apply(SleepApplyPreview preview) async {
    await _repository.accept(preview.proposal.id);
    _ref.invalidate(sleepWorkoutAdjustmentProvider);
  }

  Future<void> undo(int proposalId) async {
    await _repository.undoRecoveryAdjustment(proposalId);
    _ref.invalidate(sleepWorkoutAdjustmentProvider);
  }
}

final sleepApplyControllerProvider = Provider<SleepApplyController>(
  SleepApplyController.new,
);
