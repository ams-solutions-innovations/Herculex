import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/features/programs/application/programs_providers.dart';
import 'package:herculex/features/programs/data/weekly_adaptation_repository.dart';
import 'package:herculex/features/programs/domain/recovery_adjustment.dart';

/// One scheduled session as the "lighter today" button sees it: its working
/// sets, whether it can still change, and whether an adjustment is already in
/// force. Null when the session is gone or belongs to no program.
final lighterSessionStateProvider = FutureProvider.autoDispose
    .family<RecoveryAdjustmentState?, int>(
      (ref, scheduleId) => ref
          .watch(weeklyAdaptationRepositoryProvider)
          .recoveryAdjustmentState(scheduleId),
    );

/// What Apply would do to a session, shown before anything is written.
class LighterSessionPreview {
  const LighterSessionPreview({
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
class LighterSessionController {
  const LighterSessionController(this._ref);

  final Ref _ref;

  WeeklyAdaptationRepository get _repository =>
      _ref.read(weeklyAdaptationRepositoryProvider);

  /// The change for [state]'s session, or null when there is nothing to trim
  /// (a factor of 1 or more, too few sets, or the adjustment is in force).
  Future<LighterSessionPreview?> preview(
    RecoveryAdjustmentState state, {
    required double volumeFactor,
    required String reason,
  }) async {
    if (volumeFactor >= 1 || !state.canAdjust || state.isApplied) return null;
    final proposal = await _repository.proposeForLowRecovery(
      state.scheduleId,
      volumeFactor: volumeFactor,
      reason: reason,
    );
    if (proposal == null) return null;
    final changes = await _repository.rowChanges(proposal);
    if (changes.isEmpty) return null;
    final saved = changes.fold<int>(0, (n, c) => n + c.before - c.after);
    return LighterSessionPreview(
      proposal: proposal,
      changes: changes,
      before: state.workingSets,
      after: state.workingSets - saved,
    );
  }

  Future<void> apply(LighterSessionPreview preview) async {
    await _repository.accept(preview.proposal.id);
    _ref.invalidate(
      lighterSessionStateProvider(preview.proposal.sourceScheduleId),
    );
  }

  /// Takes back the adjustment that is in force on [state]'s session.
  Future<void> undo(RecoveryAdjustmentState state) async {
    final id = state.appliedProposalId;
    if (id == null) return;
    await _repository.undoRecoveryAdjustment(id);
    _ref.invalidate(lighterSessionStateProvider(state.scheduleId));
  }
}

final lighterSessionControllerProvider = Provider<LighterSessionController>(
  LighterSessionController.new,
);
