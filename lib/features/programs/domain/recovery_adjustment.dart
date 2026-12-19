/// One exercise whose working sets change when a recovery adjustment is
/// applied: "Squat, 4 sets to 2".
class AdaptationRowChange {
  const AdaptationRowChange({
    required this.name,
    required this.before,
    required this.after,
  });

  final String name;
  final int before;
  final int after;
}

/// Where today's session stands with respect to a recovery adjustment.
class RecoveryAdjustmentState {
  const RecoveryAdjustmentState({
    required this.scheduleId,
    required this.sessionName,
    required this.workingSets,
    required this.canAdjust,
    this.appliedProposalId,
  });

  final int scheduleId;
  final String sessionName;

  /// Working sets the session has now, with any applied adjustment counted.
  final int workingSets;

  /// True while the session can still be changed: a program session that is
  /// open and not yet started.
  final bool canAdjust;

  /// The accepted adjustment that is in force, which Undo takes back.
  final int? appliedProposalId;

  bool get isApplied => appliedProposalId != null;
}

/// "1 set", "4 sets".
String setsLabel(int sets) => sets == 1 ? '1 set' : '$sets sets';
