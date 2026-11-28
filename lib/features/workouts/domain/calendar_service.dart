import 'dart:convert';

import 'package:device_calendar/device_calendar.dart' show DeviceCalendarPlugin;
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/programs/domain/session_completion.dart';
import 'package:herculex/features/workout_report/domain/workout_report.dart';
import 'package:herculex/features/workouts/data/device_calendar_backend.dart';
import 'package:herculex/features/workouts/domain/calendar_backend.dart';
import 'package:herculex/features/workouts/domain/calendar_event_title.dart';
import 'package:intl/intl.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

export 'calendar_event_title.dart';

class CalendarSyncResult {
  final bool success;
  final int pulledCount;
  final int pushedCount;
  final String? error;

  /// The calendar account has to be connected again before syncing works.
  final bool needsReconnect;

  const CalendarSyncResult({
    required this.success,
    this.pulledCount = 0,
    this.pushedCount = 0,
    this.error,
    this.needsReconnect = false,
  });
}

class CalendarDuplicateGroup {
  const CalendarDuplicateGroup(this.marker, this.events);
  final String marker;
  final List<CalendarEventRecord> events;
}

/// Two-way sync between Herculex's schedule and a calendar — Google Calendar
/// or one on the device, whichever [backend] talks to.
///
/// Events are matched to workouts by the `[herculex_workout_id:…]` and
/// `[herculex_session_id:…]` markers in their description, never by title.
class CalendarService {
  CalendarService(
    this._db, {
    CalendarBackend? backend,
    DeviceCalendarPlugin? deviceCalendarPlugin,
  }) : backend = backend ?? DeviceCalendarBackend(deviceCalendarPlugin) {
    _ensureTimezone();
  }

  final AppDatabase _db;
  final CalendarBackend backend;

  // All entry points share one queue, including separate service instances.
  static Future<void> _pendingCalendarOperation = Future.value();

  static Future<T> _serialize<T>(Future<T> Function() operation) {
    final result = _pendingCalendarOperation.then((_) => operation());
    _pendingCalendarOperation = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return result;
  }

  static final _workoutMarker = RegExp(r'\[herculex_workout_id:(\d+)\]');
  static final _sessionMarker = RegExp(r'\[herculex_session_id:(\d+)\]');
  static final _anyMarker = RegExp(r'\[herculex_(?:workout|session)_id:\d+\]');

  /// A schedule without a start time sits at 09:00.
  static const _defaultStartMinutes = 540;
  static const _plannedLength = Duration(minutes: 90);

  /// Loads the zone database only if `main` has not: loading it again
  /// resets `tz.local` to UTC for the whole app, notifications included.
  /// The device zone is read every time — it changes when the user travels.
  Future<void> _ensureTimezone() async {
    try {
      if (!tz.timeZoneDatabase.isInitialized) tz.initializeTimeZones();
      final deviceTz = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(deviceTz.identifier));
    } catch (_) {}
  }

  /// Whether calendar access is granted, without asking.
  Future<bool> hasPermissions() => backend.isAuthorized();

  /// Asks for calendar access when it is missing.
  Future<bool> requestPermissions() => backend.authorize();

  Future<List<CalendarInfo>> getWritableCalendars() =>
      backend.writableCalendars();

  /// The dedicated "Herculex Training" calendar, created when missing.
  Future<String> findOrCreateHerculexCalendar() =>
      backend.resolveDefaultCalendar();

  /// Find duplicates only when their Herculex identity marker matches exactly.
  Future<List<CalendarDuplicateGroup>> findDuplicates({String? calendarId}) =>
      _serialize(() async {
        final id = await _calendarFor(calendarId);
        final groups = <String, List<CalendarEventRecord>>{};
        for (final event in await _yearAround(id)) {
          final marker = _anyMarker.firstMatch(event.description ?? '');
          if (marker != null) {
            groups.putIfAbsent(marker.group(0)!, () => []).add(event);
          }
        }
        return [
          for (final entry in groups.entries)
            if (entry.value.length > 1)
              CalendarDuplicateGroup(entry.key, entry.value),
        ];
      });

  /// Re-read before deletion and retain at least one event for every marker.
  Future<int> deleteSelectedDuplicates(
    List<CalendarDuplicateGroup> groups,
    Set<String> selected, {
    String? calendarId,
  }) => _serialize(() async {
    final id = await _calendarFor(calendarId);
    final events = await _yearAround(id);
    var deleted = 0;
    for (final group in groups) {
      final current = events
          .where((e) => (e.description ?? '').contains(group.marker))
          .toList();
      final candidates = current.where((e) => selected.contains(e.id));
      if (current.length < 2 || candidates.length >= current.length) continue;
      for (final event in candidates) {
        await backend.deleteEvent(id, event.id);
        deleted++;
      }
    }
    return deleted;
  });

  Future<String> _calendarFor(String? calendarId) async {
    if (!await backend.authorize()) {
      throw StateError('Calendar access not granted');
    }
    return calendarId ?? await backend.resolveDefaultCalendar();
  }

  /// A year either side of today: wide enough that an event someone moved
  /// far away is still matched instead of written a second time.
  Future<List<CalendarEventRecord>> _yearAround(
    String calendarId, [
    DateTime? around,
  ]) {
    final now = DateTime.now();
    final earliest = around != null && around.isBefore(now) ? around : now;
    final latest = around != null && around.isAfter(now) ? around : now;
    return backend.events(
      calendarId,
      earliest.subtract(const Duration(days: 365)),
      latest.add(const Duration(days: 365)),
    );
  }

  /// Full two-way sync.
  ///
  /// 1. Inbound: dates and times changed in the calendar move the matching
  ///    `scheduled_workouts` rows.
  /// 2. Outbound: schedules, their completion ticks and free workouts are
  ///    written to the calendar; skipped and removed ones are taken out.
  ///
  /// [interactive] may ask the user for access (a button press); background
  /// callers only sync when access is already there.
  Future<CalendarSyncResult> syncTwoWay({
    String? calendarId,
    bool interactive = false,
  }) => _serialize(
    () => _syncTwoWay(calendarId: calendarId, interactive: interactive),
  );

  Future<CalendarSyncResult> _syncTwoWay({
    String? calendarId,
    required bool interactive,
  }) async {
    try {
      final allowed = interactive
          ? await backend.authorize()
          : await backend.isAuthorized();
      if (!allowed) {
        return CalendarSyncResult(
          success: false,
          error: '${backend.label} is not connected',
          needsReconnect: true,
        );
      }
      await _ensureTimezone();
      final targetId = calendarId ?? await backend.resolveDefaultCalendar();

      final now = DateTime.now();
      final windowStart = now.subtract(const Duration(days: 30));
      final windowEnd = now.add(const Duration(days: 90));
      final fromIso = _iso(windowStart);
      final toIso = _iso(windowEnd);

      final calendarEvents = await _yearAround(targetId);
      final byWorkout = _byMarker(calendarEvents, _workoutMarker);

      var pulled = 0;
      for (final item in await _scheduledInRange(fromIso, toIso)) {
        final event = byWorkout[item.workout.id];
        if (item.removed || event?.start == null) continue;
        if (await _pullMove(item.workout, event!)) pulled++;
      }

      var pushed = 0;
      final rows = await _scheduledInRange(fromIso, toIso);
      final completion = await _completionBySession(
        rows.map((item) => item.workout.completedSessionId).nonNulls,
      );
      for (final item in rows) {
        final workout = item.workout;
        final event = byWorkout[workout.id];
        if (item.removed || workout.status == 'skipped') {
          if (event != null) await backend.deleteEvent(targetId, event.id);
          continue;
        }
        final draft = _scheduleDraft(
          item,
          completion[workout.completedSessionId],
        );
        if (await _write(targetId, event, draft)) pushed++;
      }

      pushed += await _pushFreeSessions(
        targetId,
        calendarEvents,
        windowStart,
        windowEnd,
      );

      return CalendarSyncResult(
        success: true,
        pulledCount: pulled,
        pushedCount: pushed,
      );
    } catch (e) {
      debugPrint('Calendar 2-way sync error: $e');
      return CalendarSyncResult(
        success: false,
        error: _describe(e),
        needsReconnect: e is CalendarAuthException,
      );
    }
  }

  /// Applies a date or time changed in the calendar. True if it moved.
  Future<bool> _pullMove(
    ScheduledWorkoutData workout,
    CalendarEventRecord event,
  ) async {
    final start = event.start!.toLocal();
    final dateIso = _iso(start);
    final minutes = start.hour * 60 + start.minute;
    final dateMoved = dateIso != workout.dateIso;
    // An all-day event keeps its date but says nothing about the time.
    final timeMoved =
        !event.allDay &&
        minutes != (workout.startTimeMinutes ?? _defaultStartMinutes);
    if (!dateMoved && !timeMoved) return false;

    await (_db.update(
      _db.scheduledWorkouts,
    )..where((t) => t.id.equals(workout.id))).write(
      ScheduledWorkoutsCompanion(
        dateIso: Value(dateIso),
        startTimeMinutes: Value(timeMoved ? minutes : workout.startTimeMinutes),
        status: Value(
          dateMoved && workout.status == 'planned' ? 'moved' : workout.status,
        ),
      ),
    );
    return true;
  }

  /// Creates [draft], or updates [existing] when its time or title is off.
  /// True when anything was written.
  Future<bool> _write(
    String calendarId,
    CalendarEventRecord? existing,
    CalendarEventDraft draft,
  ) async {
    if (existing == null) {
      await backend.createEvent(calendarId, draft);
      return true;
    }
    if (_sameMinute(existing.start, draft.start) &&
        existing.title == draft.title) {
      return false;
    }
    await backend.updateEvent(calendarId, existing.id, draft);
    return true;
  }

  /// Completed sessions that no schedule stands for — free workouts — get
  /// an event of their own. Returns how many were written.
  Future<int> _pushFreeSessions(
    String calendarId,
    List<CalendarEventRecord> events,
    DateTime from,
    DateTime to,
  ) async {
    final sessions =
        await (_db.select(_db.workoutSessions)..where(
              (t) =>
                  t.endedAt.isNotNull() &
                  t.deletedAt.isNull() &
                  t.startedAt.isBiggerOrEqualValue(from) &
                  t.startedAt.isSmallerOrEqualValue(to),
            ))
            .get();
    if (sessions.isEmpty) return 0;

    // A schedule can have moved outside this sync window while its completed
    // session remains inside it. It is still linked and must not be emitted
    // as a second, standalone calendar event.
    final linked =
        (await (_db.select(_db.scheduledWorkouts)..where(
                  (s) =>
                      s.deletedAt.isNull() &
                      s.completedSessionId.isIn(sessions.map((s) => s.id)),
                ))
                .get())
            .map((row) => row.completedSessionId)
            .nonNulls
            .toSet();

    final bySession = _byMarker(events, _sessionMarker);
    var pushed = 0;
    for (final session in sessions) {
      if (linked.contains(session.id)) continue;
      final start = tz.TZDateTime.from(session.startedAt, tz.local);
      final name = session.name?.trim() ?? '';
      final draft = CalendarEventDraft(
        title: calendarEventTitle(name.isEmpty ? 'Workout' : name, done: true),
        description:
            'Completed training session recorded in Herculex.\n'
            '[herculex_session_id:${session.id}]',
        start: start,
        end: session.endedAt != null
            ? tz.TZDateTime.from(session.endedAt!, tz.local)
            : start.add(const Duration(minutes: 60)),
      );
      if (await _write(calendarId, bySession[session.id], draft)) pushed++;
    }
    return pushed;
  }

  /// Sync one workout right away (e.g. after a move, skip or completion).
  Future<bool> syncWorkoutNow(int workoutId, {String? targetCalendarId}) =>
      _serialize(
        () => _syncWorkoutNow(workoutId, targetCalendarId: targetCalendarId),
      );

  Future<bool> _syncWorkoutNow(
    int workoutId, {
    String? targetCalendarId,
  }) async {
    try {
      if (!await backend.isAuthorized()) return false;
      await _ensureTimezone();
      final calendarId =
          targetCalendarId ?? await backend.resolveDefaultCalendar();

      final item = (await _scheduledWhere(
        _db.scheduledWorkouts.id.equals(workoutId),
      )).firstOrNull;
      if (item == null) return false;

      final sessionId = item.workout.completedSessionId;
      final completion = sessionId == null
          ? null
          : (await _completionBySession([sessionId]))[sessionId];
      final draft = _scheduleDraft(item, completion);
      // Around the new date as well, so the event at the old date is found
      // after a move of several weeks.
      final events = await _yearAround(calendarId, draft.start);
      final event = _byMarker(events, _workoutMarker)[workoutId];

      if (item.removed || item.workout.status == 'skipped') {
        if (event != null) await backend.deleteEvent(calendarId, event.id);
        return true;
      }
      if (event == null) {
        await backend.createEvent(calendarId, draft);
      } else {
        await backend.updateEvent(calendarId, event.id, draft);
      }
      return true;
    } catch (e) {
      debugPrint('Calendar single-workout sync error: $e');
      return false;
    }
  }

  /// Deletes a workout's event when the workout is deleted in Herculex.
  Future<bool> deleteWorkoutFromCalendar(
    int workoutId, {
    String? targetCalendarId,
  }) => _serialize(() async {
    try {
      if (!await backend.isAuthorized()) return false;
      final calendarId =
          targetCalendarId ?? await backend.resolveDefaultCalendar();
      for (final event in await _yearAround(calendarId)) {
        final match = _workoutMarker.firstMatch(event.description ?? '');
        if (match?.group(1) == '$workoutId') {
          await backend.deleteEvent(calendarId, event.id);
        }
      }
      return true;
    } catch (e) {
      debugPrint('Calendar delete workout error: $e');
      return false;
    }
  });

  /// Backward-compatible export method.
  Future<bool> exportScheduleToCalendar() async =>
      (await syncTwoWay(interactive: true)).success;

  CalendarEventDraft _scheduleDraft(
    ScheduledWorkoutWithDay item,
    double? completion,
  ) {
    final workout = item.workout;
    final date = DateTime.tryParse(workout.dateIso) ?? DateTime.now();
    final minutes = workout.startTimeMinutes ?? _defaultStartMinutes;
    final start = tz.TZDateTime(
      tz.local,
      date.year,
      date.month,
      date.day,
      minutes ~/ 60,
      minutes % 60,
    );
    return CalendarEventDraft(
      title: calendarEventTitle(
        item.dayName,
        done: workout.status == 'done',
        completion: completion,
      ),
      description:
          'Programmed training session scheduled via your Herculex app.\n'
          '[herculex_workout_id:${workout.id}]',
      start: start,
      end: start.add(_plannedLength),
    );
  }

  /// Session id → share of planned sets logged, for sessions with a report.
  Future<Map<int, double>> _completionBySession(
    Iterable<int> sessionIds,
  ) async {
    final ids = sessionIds.toSet();
    if (ids.isEmpty) return const {};
    final rows = await (_db.select(
      _db.workoutReports,
    )..where((r) => r.sessionId.isIn(ids))).get();
    return {
      for (final row in rows)
        row.sessionId: () {
          final report = WorkoutReport.decode(row.reportJson);
          return SessionCompletion.ratio(
            completed: report.completedSets,
            planned: report.plannedSets,
          );
        }(),
    };
  }

  Future<List<ScheduledWorkoutWithDay>> _scheduledInRange(
    String startIso,
    String endIso,
  ) => _scheduledWhere(
    _db.scheduledWorkouts.dateIso.isBiggerOrEqualValue(startIso) &
        _db.scheduledWorkouts.dateIso.isSmallerOrEqualValue(endIso),
  );

  Future<List<ScheduledWorkoutWithDay>> _scheduledWhere(
    Expression<bool> where,
  ) async {
    final sw = _db.scheduledWorkouts;
    final pd = _db.programDays;
    final pr = _db.programs;
    final rows = await (_db.select(sw).join([
      leftOuterJoin(pd, pd.id.equalsExp(sw.programDayId)),
      leftOuterJoin(pr, pr.id.equalsExp(sw.programId)),
    ])..where(where)).get();
    return [
      for (final row in rows)
        ScheduledWorkoutWithDay(
          workout: row.readTable(sw),
          dayName:
              _oneOffName(row.readTable(sw)) ??
              row.readTableOrNull(pd)?.name ??
              'Workout',
          removed: _isRemoved(
            row.readTable(sw),
            row.readTableOrNull(pd),
            row.readTableOrNull(pr),
          ),
        ),
    ];
  }

  /// No longer part of the plan: deleted, or — unless it was done — its
  /// program day deleted or its program archived.
  static bool _isRemoved(
    ScheduledWorkoutData schedule,
    ProgramDayData? day,
    ProgramData? program,
  ) {
    if (schedule.deletedAt != null) return true;
    if (schedule.status == 'done') return false;
    return day?.deletedAt != null || program?.archived == true;
  }

  static Map<int, CalendarEventRecord> _byMarker(
    List<CalendarEventRecord> events,
    RegExp marker,
  ) => {
    for (final event in events)
      if (marker.firstMatch(event.description ?? '') case final match?)
        ?int.tryParse(match.group(1)!): event,
  };

  static bool _sameMinute(DateTime? a, DateTime b) =>
      a != null &&
      (a.millisecondsSinceEpoch - b.millisecondsSinceEpoch).abs() < 60000;

  static String _iso(DateTime date) => DateFormat('yyyy-MM-dd').format(date);

  static String _describe(Object error) => switch (error) {
    CalendarAuthException(:final message) => message,
    StateError(:final message) => message,
    _ => error.toString(),
  };

  static String? _oneOffName(ScheduledWorkoutData workout) {
    if (workout.oneOffPlanJson == null) return null;
    return (jsonDecode(workout.oneOffPlanJson!) as Map)['name'] as String?;
  }
}

class ScheduledWorkoutWithDay {
  final ScheduledWorkoutData workout;
  final String dayName;

  /// Deleted, or belonging to a deleted day or archived program: its event
  /// comes out of the calendar.
  final bool removed;

  const ScheduledWorkoutWithDay({
    required this.workout,
    required this.dayName,
    this.removed = false,
  });
}
