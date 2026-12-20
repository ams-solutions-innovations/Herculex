// The earliest timed event of a day in the phone's calendar, as a reason to
// be up. Pure Dart: what is read from the calendar comes in as [CalendarSlot]s,
// and no title is ever part of one.

import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/features/sleep/domain/wake_time_recommender.dart';

/// An event starting before this many minutes after midnight is a late-night
/// one, not a reason to get up: an alarm an hour before 00:30 would ring
/// before bedtime.
const int earliestEventMinute = 4 * 60;

/// One calendar event, reduced to what the alarm may use. There is no title
/// here on purpose: nothing about what the event is leaves the calendar.
class CalendarSlot {
  const CalendarSlot({
    required this.start,
    required this.end,
    required this.allDay,
    required this.declined,
    required this.canceled,
    required this.isHerculex,
  });

  final DateTime? start;
  final DateTime? end;
  final bool allDay;

  /// The person said no to it.
  final bool declined;
  final bool canceled;

  /// Herculex wrote it (a workout synced to the calendar), so it is already
  /// counted as a session.
  final bool isHerculex;
}

/// Where timed events come from. [canRead] says whether the person has already
/// agreed, without asking; [slotsOn] is only called after it answered true.
abstract interface class CalendarEventsSource {
  Future<bool> canRead();

  Future<List<CalendarSlot>> slotsOn(DateTime day);
}

/// When the first usable event of [day] starts, or null when there is none.
///
/// Not usable: all-day and multi-day events (one that began earlier, or runs
/// past midnight), declined or cancelled ones, Herculex's own, one with no
/// start time, one before [earliestEventMinute], and one that has already
/// started at [now]. Wall-clock fields throughout, so 07:30 is 07:30 on a
/// daylight-saving day.
DateTime? firstCalendarEventStart(
  DateTime day,
  Iterable<CalendarSlot> slots, {
  required DateTime now,
}) {
  DateTime? first;
  for (final slot in slots) {
    final start = slot.start;
    final end = slot.end;
    if (start == null || slot.allDay) continue;
    if (slot.declined || slot.canceled || slot.isHerculex) continue;
    if (!_sameDay(start, day)) continue;
    if (end != null && !_sameDay(end, start)) continue;
    if (start.hour * 60 + start.minute < earliestEventMinute) continue;
    final at = DateTime(day.year, day.month, day.day, start.hour, start.minute);
    if (!at.isAfter(now)) continue;
    if (first == null || at.isBefore(first)) first = at;
  }
  return first;
}

bool _sameDay(DateTime a, DateTime b) => a.dateOnly == b.dateOnly;

/// The earlier of tomorrow's first session and first calendar event, and
/// which of them it is. A tie goes to the session. Null when neither exists.
({DateTime time, WakeAnchorKind kind})? earlierFirstEvent({
  DateTime? session,
  DateTime? calendar,
}) {
  if (calendar != null && (session == null || calendar.isBefore(session))) {
    return (time: calendar, kind: WakeAnchorKind.calendarEvent);
  }
  if (session != null) return (time: session, kind: WakeAnchorKind.firstEvent);
  return null;
}
