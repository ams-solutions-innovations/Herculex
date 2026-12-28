import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/workouts/domain/workout_heart_summary.dart';

/// Reads heart rate from the Apple Watch messages kept on this device
/// (`apple_watch_sessions`, a local table that is never synced).
class WorkoutHeartRepository {
  const WorkoutHeartRepository(this._db);

  static const table = 'apple_watch_sessions';

  final AppDatabase _db;

  Future<WorkoutHeartSummary?> read(int sessionId) async {
    final rows = await _db
        .customSelect(
          'SELECT payload_json FROM $table WHERE session_id = ?',
          variables: [Variable(sessionId)],
        )
        .get();
    for (final row in rows) {
      final envelope = jsonDecode(row.data['payload_json'] as String) as Map;
      final payload = envelope['payload'];
      final heart = payload is Map ? payload['heartRate'] : null;
      final summary = WorkoutHeartSummary.fromJson(
        heart is Map ? Map<String, dynamic>.from(heart) : null,
      );
      if (summary != null) return summary;
    }
    return null;
  }

  /// Updates when the watch's data arrives after the result is already open.
  Stream<WorkoutHeartSummary?> watch(int sessionId) =>
      Stream.multi((controller) {
        Future<void> emit() async {
          try {
            final summary = await read(sessionId);
            if (!controller.isClosed) controller.add(summary);
          } catch (error, stack) {
            if (!controller.isClosed) controller.addError(error, stack);
          }
        }

        final updates = _db
            .tableUpdates(TableUpdateQuery.onTableName(table))
            .listen((_) => unawaited(emit()));
        controller.onCancel = updates.cancel;
        unawaited(emit());
      });
}
