import 'dart:convert';

/// End-time bookkeeping for sessions on the active-workout screen.
///
/// Two separate facts that used to share one map, which is how a live
/// workout whose duration had been changed came to be treated as a reopened
/// past workout (its Discard then saved it instead of deleting it):
///
///  * [reopened] — finished sessions reopened from history for editing, and
///    the `ended_at` each one had. Membership is what makes a session "an
///    edit of a past workout".
///  * [endOverrides] — an end time the user picked with "change duration",
///    for a live workout or a reopened one.
class WorkoutEditState {
  const WorkoutEditState({
    this.reopened = const {},
    this.endOverrides = const {},
  });

  static const empty = WorkoutEditState();

  final Map<int, DateTime> reopened;
  final Map<int, DateTime> endOverrides;

  bool isReopened(int sessionId) => reopened.containsKey(sessionId);

  /// The end time to display and to save, when one is fixed: the user's
  /// pick, else a reopened session's original end. Null means "still
  /// running", so the clock keeps ticking.
  DateTime? fixedEndOf(int sessionId) =>
      endOverrides[sessionId] ?? reopened[sessionId];

  WorkoutEditState copyWith({
    Map<int, DateTime>? reopened,
    Map<int, DateTime>? endOverrides,
  }) => WorkoutEditState(
    reopened: reopened ?? this.reopened,
    endOverrides: endOverrides ?? this.endOverrides,
  );

  WorkoutEditState withoutSession(int sessionId) => WorkoutEditState(
    reopened: Map.of(reopened)..remove(sessionId),
    endOverrides: Map.of(endOverrides)..remove(sessionId),
  );

  String encode() => jsonEncode({
    'reopened': _encodeMap(reopened),
    'endOverrides': _encodeMap(endOverrides),
  });

  /// Tolerates a missing or corrupt value: losing edit bookkeeping is better
  /// than a workout screen that cannot open.
  static WorkoutEditState decode(String? raw) {
    if (raw == null || raw.isEmpty) return empty;
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      return WorkoutEditState(
        reopened: _decodeMap(json['reopened']),
        endOverrides: _decodeMap(json['endOverrides']),
      );
    } catch (_) {
      return empty;
    }
  }

  static Map<String, String> _encodeMap(Map<int, DateTime> map) => {
    for (final e in map.entries) '${e.key}': e.value.toUtc().toIso8601String(),
  };

  static Map<int, DateTime> _decodeMap(Object? value) {
    if (value is! Map) return const {};
    final out = <int, DateTime>{};
    for (final e in value.entries) {
      final id = int.tryParse('${e.key}');
      final at = DateTime.tryParse('${e.value}');
      if (id != null && at != null) out[id] = at.toLocal();
    }
    return out;
  }
}
