import 'package:drift/drift.dart';

import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/nutrition/data/watch_command_inbox.dart';

class FastingRepository {
  final AppDatabase _db;
  final Clock _clock;

  FastingRepository(this._db, this._clock);

  Future<int> startSession(
    int targetSeconds, {
    DateTime? customStartTime,
  }) async {
    // Ensure we don't have another active session running. If we do, close it.
    final active = await (_db.select(
      _db.fastingSessions,
    )..where((t) => t.endedAt.isNull())).get();
    for (var i = 0; i < active.length; i++) {
      await endSession(completed: false);
    }

    return _db
        .into(_db.fastingSessions)
        .insert(
          FastingSessionsCompanion.insert(
            startedAt: customStartTime ?? _clock.now(),
            targetSeconds: targetSeconds,
            completed: const Value(false),
          ),
        );
  }

  Future<void> endSession({bool completed = true, DateTime? endedAt}) async {
    final active =
        await (_db.select(_db.fastingSessions)
              ..where((t) => t.endedAt.isNull())
              ..orderBy([
                (t) => OrderingTerm(
                  expression: t.startedAt,
                  mode: OrderingMode.desc,
                ),
              ])
              ..limit(1))
            .getSingleOrNull();

    if (active == null) return;

    await (_db.update(
      _db.fastingSessions,
    )..where((t) => t.id.equals(active.id))).write(
      FastingSessionsCompanion(
        endedAt: Value(endedAt ?? _clock.now()),
        completed: Value(completed),
      ),
    );
  }

  Future<int> insertCompletedSession({
    required DateTime startedAt,
    required DateTime endedAt,
    required int targetSeconds,
    bool completed = true,
  }) async {
    return _db
        .into(_db.fastingSessions)
        .insert(
          FastingSessionsCompanion.insert(
            startedAt: startedAt,
            endedAt: Value(endedAt),
            targetSeconds: targetSeconds,
            completed: Value(completed),
          ),
        );
  }

  /// The fast that began at [start], running or saved. The database keeps
  /// whole seconds and the watch milliseconds, hence the second of leeway.
  Future<FastingSessionData?> sessionStartedAt(DateTime start) {
    const leeway = Duration(seconds: 1);
    return (_db.select(_db.fastingSessions)
          ..where(
            (t) =>
                t.deletedAt.isNull() &
                t.startedAt.isBiggerThanValue(start.subtract(leeway)) &
                t.startedAt.isSmallerThanValue(start.add(leeway)),
          )
          ..limit(1))
        .getSingleOrNull();
  }

  /// Whether a fast, running or saved, began at [start] or later.
  Future<bool> startedSince(DateTime start) async =>
      (await (_db.select(_db.fastingSessions)
            ..where(
              (t) =>
                  t.deletedAt.isNull() &
                  t.startedAt.isBiggerThanValue(
                    start.subtract(const Duration(seconds: 1)),
                  ),
            )
            ..limit(1))
          .getSingleOrNull()) !=
      null;

  /// Whether any fast, running or saved, shares time with [start]..[end].
  Future<bool> overlaps(DateTime start, DateTime end) async =>
      (await (_db.select(_db.fastingSessions)
            ..where(
              (t) =>
                  t.deletedAt.isNull() &
                  t.startedAt.isSmallerThanValue(end) &
                  (t.endedAt.isNull() | t.endedAt.isBiggerThanValue(start)),
            )
            ..limit(1))
          .getSingleOrNull()) !=
      null;

  Future<void> deleteSession(int id) => _db.transaction(() async {
    final session = await (_db.select(
      _db.fastingSessions,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    if (session == null) return;
    await WatchCommandInbox(_db).forgetFast(session.startedAt);
    await (_db.delete(_db.fastingSessions)..where((t) => t.id.equals(id))).go();
  });

  /// Correct an ended fast, or close the specific running fast shown by
  /// the end dialog. A watch sync may have replaced it while the picker was
  /// open. Read and validate inside the same transaction as the write.
  Future<FastingSessionData> updateSessionTimes(
    int id, {
    DateTime? startedAt,
    DateTime? endedAt,
    bool finishActive = false,
  }) => _db.transaction(() async {
    final sessions = _db.fastingSessions;
    final session = await (_db.select(
      sessions,
    )..where((s) => s.id.equals(id) & s.deletedAt.isNull())).getSingleOrNull();
    if (session == null || (session.endedAt == null) != finishActive) {
      throw const FormatException('This fast has changed. Open it again.');
    }

    final start = startedAt ?? session.startedAt;
    final end = endedAt ?? session.endedAt;
    // Drift stores these timestamps as whole seconds.
    if (end == null ||
        end.millisecondsSinceEpoch ~/ 1000 <=
            start.millisecondsSinceEpoch ~/ 1000) {
      throw const FormatException('The end must be after the start.');
    }
    if (end.isAfter(_clock.now())) {
      throw const FormatException('The end cannot be in the future.');
    }
    // Adjacent fasts can share an endpoint. A running fast has no upper bound.
    final conflict =
        await (_db.select(sessions)
              ..where(
                (s) =>
                    s.id.equals(id).not() &
                    s.deletedAt.isNull() &
                    s.startedAt.isSmallerThanValue(end) &
                    (s.endedAt.isNull() | s.endedAt.isBiggerThanValue(start)),
              )
              ..limit(1))
            .getSingleOrNull();
    if (conflict != null) {
      throw const FormatException('These times overlap another fast.');
    }

    final changes = FastingSessionsCompanion(
      startedAt: Value(start),
      endedAt: Value(end),
      completed: finishActive ? const Value(true) : const Value.absent(),
    );
    await (_db.update(sessions)..where((s) => s.id.equals(id))).write(changes);
    return session.copyWithCompanion(changes);
  });

  /// Throws a [FormatException] saying why a fast that is still running cannot
  /// have started at [start]. [id] is that fast; null for one not started yet.
  Future<void> checkStartTime(DateTime start, {int? id}) async {
    if (start.isAfter(_clock.now())) {
      throw const FormatException('The start cannot be in the future.');
    }
    // A running fast has no end yet, so any fast ending later overlaps it.
    final conflict =
        await (_db.select(_db.fastingSessions)
              ..where(
                (s) =>
                    (id == null
                        ? const Constant(true)
                        : s.id.equals(id).not()) &
                    s.deletedAt.isNull() &
                    (s.endedAt.isNull() | s.endedAt.isBiggerThanValue(start)),
              )
              ..limit(1))
            .getSingleOrNull();
    if (conflict != null) {
      throw const FormatException('These times overlap another fast.');
    }
  }

  /// Moves the start of the running fast [id].
  Future<void> updateSessionStartTime(int id, DateTime newStartTime) =>
      _db.transaction(() async {
        final sessions = _db.fastingSessions;
        final session =
            await (_db.select(sessions)
                  ..where((s) => s.id.equals(id) & s.deletedAt.isNull()))
                .getSingleOrNull();
        if (session == null || session.endedAt != null) {
          throw const FormatException('This fast has changed. Open it again.');
        }
        await checkStartTime(newStartTime, id: id);
        await (_db.update(sessions)..where((s) => s.id.equals(id))).write(
          FastingSessionsCompanion(startedAt: Value(newStartTime)),
        );
      });

  Future<void> updateSessionTarget(int id, int targetSeconds) async {
    await (_db.update(_db.fastingSessions)..where((t) => t.id.equals(id)))
        .write(FastingSessionsCompanion(targetSeconds: Value(targetSeconds)));
  }

  Future<void> updateSessionCompletion(
    int id,
    bool completed, {
    DateTime? endedAt,
  }) async {
    await (_db.update(
      _db.fastingSessions,
    )..where((t) => t.id.equals(id))).write(
      FastingSessionsCompanion(
        completed: Value(completed),
        endedAt: endedAt == null ? const Value.absent() : Value(endedAt),
      ),
    );
  }

  Stream<FastingSessionData?> watchActiveSession() {
    return (_db.select(_db.fastingSessions)
          ..where((t) => t.endedAt.isNull())
          ..orderBy([
            (t) =>
                OrderingTerm(expression: t.startedAt, mode: OrderingMode.desc),
          ])
          ..limit(1))
        .watchSingleOrNull();
  }

  Future<FastingSessionData?> activeSession() {
    return (_db.select(_db.fastingSessions)
          ..where((t) => t.endedAt.isNull())
          ..orderBy([
            (t) =>
                OrderingTerm(expression: t.startedAt, mode: OrderingMode.desc),
          ])
          ..limit(1))
        .getSingleOrNull();
  }

  SimpleSelectStatement<$FastingSessionsTable, FastingSessionData>
  _historyQuery(int limit) => _db.select(_db.fastingSessions)
    ..where((t) => t.endedAt.isNotNull())
    ..orderBy([
      (t) => OrderingTerm(expression: t.startedAt, mode: OrderingMode.desc),
    ])
    ..limit(limit);

  Stream<List<FastingSessionData>> watchHistory({int limit = 50}) =>
      _historyQuery(limit).watch();

  /// One-shot read of the same rows [watchHistory] streams.
  ///
  /// Callers that need the history *once* — ending a fast, evaluating
  /// achievements — must use this rather than `watchHistory().first`.
  /// Subscribing to a stream to take a single value leaves the caller waiting
  /// on a broadcast that may not arrive promptly, and on the end-fast path
  /// that read sat between the user's tap and `cancelFastingGoal()`, so a slow
  /// first emission left a scheduled notification alive and the session not
  /// ended.
  Future<List<FastingSessionData>> history({int limit = 50}) =>
      _historyQuery(limit).get();

  /// Non-deleted fasts that started at or after [from], the running one
  /// included.
  Future<List<FastingSessionData>> sessionsStartedSince(DateTime from) =>
      (_db.select(_db.fastingSessions)
            ..where(
              (t) =>
                  t.deletedAt.isNull() & t.startedAt.isBiggerOrEqualValue(from),
            )
            ..orderBy([(t) => OrderingTerm(expression: t.startedAt)]))
          .get();

  Future<int> currentStreak() async {
    final completedSessions =
        await (_db.select(_db.fastingSessions)
              ..where((t) => t.completed.equals(true) & t.endedAt.isNotNull())
              ..orderBy([
                (t) => OrderingTerm(
                  expression: t.endedAt,
                  mode: OrderingMode.desc,
                ),
              ]))
            .get();

    if (completedSessions.isEmpty) return 0;

    int streak = 0;
    DateTime checkDate = _clock.now();

    // Normalise to date-only comparison
    DateTime today = DateTime(checkDate.year, checkDate.month, checkDate.day);

    // If the most recent completed fast ended before yesterday, streak is broken
    final mostRecentEnd = completedSessions.first.endedAt!;
    final daysSinceMostRecent = mostRecentEnd.calendarDaysUntil(today);
    if (daysSinceMostRecent > 1) {
      return 0;
    }

    for (final session in completedSessions) {
      final ended = session.endedAt!;
      final sessionDate = DateTime(ended.year, ended.month, ended.day);
      final diff = sessionDate.calendarDaysUntil(today);

      if (diff == 0 || diff == 1) {
        streak++;
        // Shift our check date to yesterday relative to the current sessionDate to continue checking backward
        today = sessionDate.addDays(-1);
      } else {
        break;
      }
    }

    return streak;
  }

  Future<double> averageEatingWindow(int days) async {
    final cutoff = _clock.now().addDays(-days);
    final sessions =
        await (_db.select(_db.fastingSessions)
              ..where(
                (t) =>
                    t.endedAt.isNotNull() &
                    t.startedAt.isBiggerOrEqualValue(cutoff),
              )
              ..orderBy([
                (t) => OrderingTerm(
                  expression: t.startedAt,
                  mode: OrderingMode.asc,
                ),
              ]))
            .get();

    if (sessions.isEmpty) {
      return 8.0; // Standard default eating window (16:8)
    }

    if (sessions.length == 1) {
      final s = sessions.first;
      final fastDuration = s.endedAt!.difference(s.startedAt);
      final eatingHrs = 24.0 - (fastDuration.inSeconds / 3600.0);
      return eatingHrs.clamp(0.0, 24.0);
    }

    int totalEatingSeconds = 0;
    int count = 0;
    for (int i = 0; i < sessions.length - 1; i++) {
      final end = sessions[i].endedAt!;
      final nextStart = sessions[i + 1].startedAt;
      final diff = nextStart.difference(end);

      // Reasonable interval between fasts for an eating window (under 36h)
      if (diff.inHours > 0 && diff.inHours < 36) {
        totalEatingSeconds += diff.inSeconds;
        count++;
      }
    }

    if (count == 0) {
      double sum = 0;
      for (final s in sessions) {
        final fastDuration = s.endedAt!.difference(s.startedAt);
        sum += 24.0 - (fastDuration.inSeconds / 3600.0);
      }
      return (sum / sessions.length).clamp(0.0, 24.0);
    }

    return (totalEatingSeconds / count) / 3600.0;
  }

  // ── Auto-schedule (Phase 6) ──

  Stream<List<FastingScheduleData>> watchSchedules() {
    return (_db.select(
      _db.fastingSchedules,
    )..orderBy([(t) => OrderingTerm(expression: t.startTimeMinutes)])).watch();
  }

  Future<FastingScheduleData?> schedule(int id) {
    return (_db.select(
      _db.fastingSchedules,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  Future<int> createSchedule({
    required String planName,
    int? customTargetSeconds,
    required int daysOfWeek,
    required int startTimeMinutes,
    bool enabled = true,
    bool autoStart = false,
  }) {
    return _db
        .into(_db.fastingSchedules)
        .insert(
          FastingSchedulesCompanion.insert(
            planName: planName,
            customTargetSeconds: Value(customTargetSeconds),
            daysOfWeek: daysOfWeek,
            startTimeMinutes: startTimeMinutes,
            enabled: Value(enabled),
            autoStart: Value(autoStart),
          ),
        );
  }

  Future<void> updateSchedule(
    int id, {
    required String planName,
    int? customTargetSeconds,
    required int daysOfWeek,
    required int startTimeMinutes,
    required bool enabled,
    required bool autoStart,
  }) {
    return (_db.update(
      _db.fastingSchedules,
    )..where((t) => t.id.equals(id))).write(
      FastingSchedulesCompanion(
        planName: Value(planName),
        customTargetSeconds: Value(customTargetSeconds),
        daysOfWeek: Value(daysOfWeek),
        startTimeMinutes: Value(startTimeMinutes),
        enabled: Value(enabled),
        autoStart: Value(autoStart),
      ),
    );
  }

  Future<void> setScheduleEnabled(int id, bool enabled) {
    return (_db.update(_db.fastingSchedules)..where((t) => t.id.equals(id)))
        .write(FastingSchedulesCompanion(enabled: Value(enabled)));
  }

  Future<void> deleteSchedule(int id) {
    return (_db.delete(
      _db.fastingSchedules,
    )..where((t) => t.id.equals(id))).go();
  }

  // ── Fasting stages & bodily milestones (v36) ──

  Stream<List<FastingStageData>> watchFastingStages() {
    return (_db.select(
      _db.fastingStages,
    )..orderBy([(t) => OrderingTerm(expression: t.hour)])).watch();
  }

  Future<List<FastingStageData>> fastingStages() {
    return (_db.select(
      _db.fastingStages,
    )..orderBy([(t) => OrderingTerm(expression: t.hour)])).get();
  }

  Future<FastingStageData?> fastingStage(int hour) {
    return (_db.select(
      _db.fastingStages,
    )..where((t) => t.hour.equals(hour))).getSingleOrNull();
  }
}
