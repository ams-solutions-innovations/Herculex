import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/workouts/domain/calendar_backend.dart';
import 'package:herculex/features/workouts/domain/calendar_service.dart';
import 'package:intl/intl.dart';

import '../../support/test_database.dart';

/// A calendar held in memory.
class _MemoryCalendar implements CalendarBackend {
  final stored = <String, CalendarEventRecord>{};
  bool authorized = true;
  int authorizeCalls = 0;
  var _next = 0;

  @override
  String get label => 'Test calendar';

  @override
  Future<bool> isAuthorized() async => authorized;

  @override
  Future<bool> authorize() async {
    authorizeCalls++;
    return authorized;
  }

  @override
  Future<List<CalendarInfo>> writableCalendars() async => const [];

  @override
  Future<String> resolveDefaultCalendar() async => 'cal';

  @override
  Future<List<CalendarEventRecord>> events(
    String calendarId,
    DateTime from,
    DateTime to,
  ) async => [
    for (final e in stored.values)
      if (e.start != null && !e.start!.isBefore(from) && e.start!.isBefore(to))
        e,
  ];

  @override
  Future<String> createEvent(String calendarId, CalendarEventDraft d) async {
    final id = 'event-${++_next}';
    stored[id] = _record(id, d);
    return id;
  }

  @override
  Future<void> updateEvent(
    String calendarId,
    String eventId,
    CalendarEventDraft d,
  ) async => stored[eventId] = _record(eventId, d);

  @override
  Future<void> deleteEvent(String calendarId, String eventId) async =>
      stored.remove(eventId);

  static CalendarEventRecord _record(String id, CalendarEventDraft d) =>
      CalendarEventRecord(
        id: id,
        title: d.title,
        description: d.description,
        start: d.start,
        end: d.end,
      );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late _MemoryCalendar calendar;
  late CalendarService service;

  final today = DateTime.now();
  String iso(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

  setUp(() async {
    db = await openTestDatabase();
    calendar = _MemoryCalendar();
    service = CalendarService(db, backend: calendar);
  });
  tearDown(() async => db.close());

  Future<int> schedule({int? programId, String status = 'planned'}) => db
      .into(db.scheduledWorkouts)
      .insert(
        ScheduledWorkoutsCompanion.insert(
          dateIso: iso(today),
          // Midday, so the event stays on the same date in any test zone.
          startTimeMinutes: const Value(720),
          programId: Value(programId),
          status: Value(status),
          oneOffPlanJson: const Value('{"name":"Push"}'),
        ),
      );

  Future<void> update(int id, ScheduledWorkoutsCompanion change) => (db.update(
    db.scheduledWorkouts,
  )..where((s) => s.id.equals(id))).write(change);

  Iterable<CalendarEventRecord> eventsFor(int id) => calendar.stored.values
      .where((e) => e.description!.contains('[herculex_workout_id:$id]'));

  test('skipping a workout takes its event out of the calendar', () async {
    final id = await schedule();
    expect((await service.syncTwoWay()).success, isTrue);
    expect(eventsFor(id), hasLength(1));

    await update(
      id,
      const ScheduledWorkoutsCompanion(status: Value('skipped')),
    );
    expect((await service.syncTwoWay()).success, isTrue);
    expect(eventsFor(id), isEmpty);
  });

  test('a deleted schedule loses its event', () async {
    final id = await schedule();
    await service.syncTwoWay();
    await update(id, ScheduledWorkoutsCompanion(deletedAt: Value(today)));

    await service.syncTwoWay();
    expect(eventsFor(id), isEmpty);
  });

  test(
    'archiving a program removes planned events and keeps done ones',
    () async {
      final programId = await db
          .into(db.programs)
          .insert(ProgramsCompanion.insert(name: 'Block'));
      final planned = await schedule(programId: programId);
      final done = await schedule(programId: programId, status: 'done');
      await service.syncTwoWay();
      expect(eventsFor(planned), hasLength(1));

      await (db.update(db.programs)..where((p) => p.id.equals(programId)))
          .write(const ProgramsCompanion(archived: Value(true)));
      await service.syncTwoWay();

      expect(eventsFor(planned), isEmpty);
      expect(eventsFor(done), hasLength(1));
    },
  );

  test('an event made all-day moves the date and keeps the time', () async {
    final id = await schedule();
    await service.syncTwoWay();
    final event = eventsFor(id).single;
    final tomorrow = DateTime(today.year, today.month, today.day + 1);
    calendar.stored[event.id] = CalendarEventRecord(
      id: event.id,
      title: event.title,
      description: event.description,
      start: tomorrow,
      end: tomorrow.add(const Duration(days: 1)),
      allDay: true,
    );

    final result = await service.syncTwoWay();
    expect(result.pulledCount, 1);
    final row = await (db.select(
      db.scheduledWorkouts,
    )..where((s) => s.id.equals(id))).getSingle();
    expect(row.dateIso, iso(tomorrow));
    expect(row.startTimeMinutes, 720);
    expect(row.status, 'moved');
  });

  test('background syncs never ask for access; a button press may', () async {
    calendar.authorized = false;

    final background = await service.syncTwoWay();
    expect(background.success, isFalse);
    expect(background.needsReconnect, isTrue);
    expect(calendar.authorizeCalls, 0);

    await service.syncTwoWay(interactive: true);
    expect(calendar.authorizeCalls, 1);
  });

  test('a backend auth failure is reported as needing a reconnect', () async {
    await schedule();
    final failing = _FailingCalendar();
    final result = await CalendarService(db, backend: failing).syncTwoWay();
    expect(result.success, isFalse);
    expect(result.needsReconnect, isTrue);
    expect(result.error, 'Connect again');
  });
}

class _FailingCalendar extends _MemoryCalendar {
  @override
  Future<List<CalendarEventRecord>> events(
    String calendarId,
    DateTime from,
    DateTime to,
  ) async => throw const CalendarAuthException('Connect again');
}
