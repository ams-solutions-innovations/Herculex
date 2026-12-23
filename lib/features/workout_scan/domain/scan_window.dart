/// What is already known about when the reviewed workout happened: the times
/// of the workout being completed, or the ones the user set.
///
/// Pure Dart: no Flutter, no Drift.
library;

class ScanWindow {
  final DateTime startedAt;
  final DateTime endedAt;

  /// Energy the health store recorded, null when unknown.
  final int? caloriesKcal;

  /// The health store's id of the workout being completed, so it is not
  /// offered again.
  final String? healthId;

  /// The health summary this draft is meant to fill, if it is already here.
  final int? sessionId;

  const ScanWindow({
    required this.startedAt,
    required this.endedAt,
    this.caloriesKcal,
    this.healthId,
    this.sessionId,
  });
}
