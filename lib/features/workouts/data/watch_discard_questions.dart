import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/nutrition/data/wear_sync_service.dart';
import 'package:herculex/features/workouts/data/workout_heart_repository.dart';

/// A workout the watch finished although it was discarded on the phone.
class WatchDiscardQuestion {
  const WatchDiscardQuestion({
    required this.entityId,
    required this.workoutName,
    required this.event,
  });

  final String entityId;
  final String workoutName;

  /// The watch's "finished" message, held until the person answers.
  final Map<String, dynamic> event;
}

/// Kept beside the other watch state in `apple_watch_sessions`, in the row
/// that remembers the deleted workout.
class WatchDiscardQuestions {
  const WatchDiscardQuestions(this._db);

  /// Marks a workout thrown away while running: only that one can conflict
  /// with a finish the watch made on its own.
  static const awaiting = '{"discardedRunning":true}';
  static const _held = 'finishedOnWatch';
  static const _table = WorkoutHeartRepository.table;

  final AppDatabase _db;

  /// Keeps the watch's finish for later. Does nothing unless [entityId] was
  /// discarded while running and has not been asked about yet.
  Future<void> hold(String entityId, Map<String, dynamic> event) async {
    await _db.customStatement(
      'UPDATE $_table SET payload_json = ? '
      'WHERE entity_id = ? AND session_id IS NULL AND payload_json = ?',
      [
        jsonEncode({_held: event}),
        entityId,
        awaiting,
      ],
    );
    _changed();
  }

  Stream<List<WatchDiscardQuestion>> watch() => Stream.multi((controller) {
    Future<void> emit() async {
      try {
        final open = await _open();
        if (!controller.isClosed) controller.add(open);
      } catch (error, stack) {
        if (!controller.isClosed) controller.addError(error, stack);
      }
    }

    final updates = _db
        .tableUpdates(const TableUpdateQuery.onTableName(_table))
        .listen((_) => emit());
    controller.onCancel = updates.cancel;
    emit();
  });

  Future<List<WatchDiscardQuestion>> _open() async {
    final rows = await _db
        .customSelect(
          'SELECT entity_id, payload_json FROM $_table '
          'WHERE session_id IS NULL AND payload_json LIKE ?',
          variables: [Variable('{"$_held"%')],
        )
        .get();
    return [
      for (final row in rows)
        _question(
          row.data['entity_id'] as String,
          Map<String, dynamic>.from(
            (jsonDecode(row.data['payload_json'] as String) as Map)[_held]
                as Map,
          ),
        ),
    ];
  }

  WatchDiscardQuestion _question(String entityId, Map<String, dynamic> event) {
    final envelope = jsonDecode(event['session_json'] as String) as Map;
    final template = (envelope['payload'] as Map)['template'];
    final name = template is Map ? template['name'] as String? : null;
    return WatchDiscardQuestion(
      entityId: entityId,
      workoutName: name ?? 'Workout',
      event: event,
    );
  }

  /// Brings the watch's workout in after all. False when it could not be
  /// saved; the question then stays.
  Future<bool> keep(WatchDiscardQuestion question) async {
    final apply = WearSyncService.onAppleWatchWorkoutEvent;
    if (apply == null) return false;
    final saved = await apply({
      ...question.event,
      // Its own receipt: the first delivery of this message is spent.
      'eventId': '${question.event['eventId']}:kept',
      'keptByUser': true,
    });
    if (saved) _changed();
    return saved;
  }

  /// The workout stays deleted, and the watch drops it too.
  Future<bool> discard(WatchDiscardQuestion question) async {
    await WearSyncService().endWorkoutOnWatch(
      question.entityId,
      outcome: 'removed',
    );
    await _db.customStatement(
      "UPDATE $_table SET payload_json = '{}' WHERE entity_id = ?",
      [question.entityId],
    );
    _changed();
    return true;
  }

  void _changed() => _db.notifyUpdates({const TableUpdate(_table)});
}
