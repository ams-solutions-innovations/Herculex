import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/sleep/domain/calendar_first_event.dart';
import 'package:herculex/features/sleep/domain/wake_alarm.dart';
import 'package:herculex/features/sleep/domain/wake_time_recommender.dart';

// Tomorrow is Mon 21 Dec 2026; "now" is the evening of Sun 20 Dec.
final _tomorrow = DateTime(2026, 12, 21);
final _now = DateTime(2026, 12, 20, 21, 30);

CalendarSlot _slot(
  DateTime start, {
  DateTime? end,
  bool allDay = false,
  bool declined = false,
  bool canceled = false,
  bool own = false,
}) => CalendarSlot(
  start: start,
  end: end ?? start.add(const Duration(hours: 1)),
  allDay: allDay,
  declined: declined,
  canceled: canceled,
  isHerculex: own,
);

DateTime _at(int hour, [int minute = 0, int day = 21]) =>
    DateTime(2026, 12, day, hour, minute);

DateTime? _first(List<CalendarSlot> slots, {DateTime? now, DateTime? day}) =>
    firstCalendarEventStart(day ?? _tomorrow, slots, now: now ?? _now);

void main() {
  group('firstCalendarEventStart', () {
    test('is null with no events', () {
      expect(_first(const []), isNull);
    });

    test('ignores an all-day event', () {
      expect(_first([_slot(_at(0), end: _at(0, 0, 22), allDay: true)]), isNull);
    });

    test('is the earliest of two events, in any order', () {
      final slots = [_slot(_at(14)), _slot(_at(8, 30))];
      expect(_first(slots), _at(8, 30));
      expect(_first(slots.reversed.toList()), _at(8, 30));
    });

    test('ignores declined, cancelled and Herculex own events', () {
      expect(
        _first([
          _slot(_at(7), declined: true),
          _slot(_at(7, 15), canceled: true),
          _slot(_at(7, 30), own: true),
          _slot(_at(10)),
        ]),
        _at(10),
      );
    });

    test('ignores an event with no start time', () {
      const open = CalendarSlot(
        start: null,
        end: null,
        allDay: false,
        declined: false,
        canceled: false,
        isHerculex: false,
      );
      expect(_first(const [open]), isNull);
    });

    test('ignores an event on another day', () {
      expect(
        _first([
          _slot(_at(23, 30, 20)),
          _slot(_at(7, 0, 22)),
          // Started yesterday, still running tomorrow morning.
          _slot(_at(18, 0, 20), end: _at(9)),
        ]),
        isNull,
      );
    });

    test('ignores an event that runs past midnight', () {
      expect(_first([_slot(_at(22), end: _at(1, 0, 22))]), isNull);
    });

    test('ignores an event before 04:00 (00:30 tomorrow)', () {
      expect(_first([_slot(_at(0, 30))]), isNull);
      expect(_first([_slot(_at(3, 59))]), isNull);
      expect(_first([_slot(_at(4))]), _at(4));
    });

    test('ignores an event that has already started', () {
      // 00:30 on the sleep day's evening: tomorrow is today's date.
      final day = DateTime(2026, 12, 21);
      final now = DateTime(2026, 12, 21, 0, 30);
      expect(
        _first([_slot(_at(0, 10)), _slot(_at(7))], now: now, day: day),
        _at(7),
      );
    });

    test('keeps the wall-clock time on the spring-forward day', () {
      // Sun 29 Mar 2026: 02:00 became 03:00 in CET.
      final day = DateTime(2026, 3, 29);
      final start = DateTime(2026, 3, 29, 7, 30);
      expect(
        firstCalendarEventStart(day, [
          _slot(start, end: DateTime(2026, 3, 29, 8, 30)),
        ], now: DateTime(2026, 3, 28, 22)),
        start,
      );
    });

    test('keeps the wall-clock time on the fall-back day', () {
      final day = DateTime(2026, 10, 25);
      final start = DateTime(2026, 10, 25, 7, 30);
      expect(
        firstCalendarEventStart(day, [
          _slot(start, end: DateTime(2026, 10, 25, 8, 30)),
        ], now: DateTime(2026, 10, 24, 22)),
        start,
      );
    });
  });

  group('the earlier of a session and a calendar event', () {
    test('a calendar event before the session wins and is named', () {
      final by = chooseWakeBy(
        firstEvent: _at(7, 30),
        firstEventKind: WakeAnchorKind.calendarEvent,
      );
      expect(by?.time, _at(6, 30));
      expect(by?.kind, WakeAnchorKind.calendarEvent);
    });

    test('earlierFirstEvent picks the earlier source', () {
      final session = _at(9);
      final calendar = _at(7, 30);
      final both = earlierFirstEvent(session: session, calendar: calendar);
      expect(both?.time, calendar);
      expect(both?.kind, WakeAnchorKind.calendarEvent);
      final late = earlierFirstEvent(session: session, calendar: _at(10));
      expect(late?.time, session);
      expect(late?.kind, WakeAnchorKind.firstEvent);
    });

    test('earlierFirstEvent prefers the session on a tie', () {
      final tie = earlierFirstEvent(session: _at(8), calendar: _at(8));
      expect(tie?.kind, WakeAnchorKind.firstEvent);
    });

    test('earlierFirstEvent handles one or neither', () {
      expect(earlierFirstEvent(session: _at(9))?.time, _at(9));
      expect(
        earlierFirstEvent(calendar: _at(9))?.kind,
        WakeAnchorKind.calendarEvent,
      );
      expect(earlierFirstEvent(), isNull);
    });
  });

  test('a session without a calendar still gives the old answer', () {
    expect(
      firstSessionStart(_tomorrow, [(status: 'planned', startMinutes: 450)]),
      _at(7, 30),
    );
  });
}
