import 'package:device_calendar/device_calendar.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/core/utils/local_timezone.dart';
import 'package:herculex/features/sleep/domain/calendar_first_event.dart';
import 'package:herculex/features/workouts/domain/calendar_backend.dart';

/// Reads the day's events from the calendars on the phone, for the wake-up
/// alarm. Read-only: nothing is written, and no title is kept or logged.
///
/// It never asks. [canRead] is the plugin's own "read and write granted"
/// answer: a write-only grant (all the workout sync needs) cannot read events,
/// so it counts as no.
class DeviceCalendarEventsSource implements CalendarEventsSource {
  DeviceCalendarEventsSource([DeviceCalendarPlugin? plugin])
    : _plugin = plugin ?? DeviceCalendarPlugin();

  final DeviceCalendarPlugin _plugin;

  @override
  Future<bool> canRead() async {
    try {
      final granted = await _plugin.hasPermissions();
      return granted.isSuccess && granted.data == true;
    } on Object {
      return false;
    }
  }

  @override
  Future<List<CalendarSlot>> slotsOn(DateTime day) async {
    // The plugin answers in `tz.local`; it follows the phone when travelling.
    await ensureLocalTimezone();
    final calendars = await _plugin.retrieveCalendars();
    final all = calendars.data;
    if (!calendars.isSuccess || all == null) return const [];
    final from = day.dateOnly;
    final to = day.addDays(1).dateOnly;
    final slots = <CalendarSlot>[];
    for (final calendar in all) {
      final id = calendar.id;
      if (id == null) continue;
      final result = await _plugin.retrieveEvents(
        id,
        RetrieveEventsParams(startDate: from, endDate: to),
      );
      final events = result.data;
      if (!result.isSuccess || events == null) continue;
      final ours = calendar.name == herculexCalendarName;
      for (final event in events) {
        slots.add(_slot(event, herculexCalendar: ours));
      }
    }
    return slots;
  }

  /// Wall-clock fields only: the plugin's times are in the device zone, and a
  /// 07:30 event is 07:30 whatever the offset on that date.
  static CalendarSlot _slot(Event event, {required bool herculexCalendar}) {
    DateTime? wall(DateTime? t) =>
        t == null ? null : DateTime(t.year, t.month, t.day, t.hour, t.minute);
    return CalendarSlot(
      start: wall(event.start),
      end: wall(event.end),
      allDay: event.allDay ?? false,
      declined: _declined(event),
      canceled: event.status == EventStatus.Canceled,
      isHerculex:
          herculexCalendar || (event.description ?? '').contains('[herculex_'),
    );
  }

  static bool _declined(Event event) {
    for (final a in event.attendees ?? const <Attendee?>[]) {
      if (a == null || !a.isCurrentUser) continue;
      if (a.iosAttendeeDetails?.attendanceStatus ==
              IosAttendanceStatus.Declined ||
          a.androidAttendeeDetails?.attendanceStatus ==
              AndroidAttendanceStatus.Declined) {
        return true;
      }
    }
    return false;
  }
}
