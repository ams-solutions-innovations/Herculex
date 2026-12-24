import 'package:collection/collection.dart';
import 'package:device_calendar/device_calendar.dart';
import 'package:flutter/material.dart';
import 'package:herculex/features/workouts/domain/calendar_backend.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:timezone/timezone.dart' as tz;

/// Calendars stored on the phone (Samsung, iCloud, Google accounts synced by
/// the OS), through the `device_calendar` plugin.
class DeviceCalendarBackend implements CalendarBackend {
  DeviceCalendarBackend([DeviceCalendarPlugin? plugin])
    : _plugin = plugin ?? DeviceCalendarPlugin();

  final DeviceCalendarPlugin _plugin;

  /// The plugin's own events from the last read, by id. Updates go through
  /// these objects so whatever the sync does not manage — reminders,
  /// location, attendees — survives the write.
  final _lastRead = <String, Event>{};

  @override
  String get label => 'Device calendar';

  @override
  Future<bool> isAuthorized() async {
    try {
      final granted = await _plugin.hasPermissions();
      if (granted.isSuccess && granted.data == true) return true;
    } catch (_) {}

    try {
      if ((await Permission.calendarFullAccess.status).isGranted) return true;
      if ((await Permission.calendarWriteOnly.status).isGranted) return true;
    } catch (_) {}

    return false;
  }

  @override
  Future<bool> authorize() async {
    if (await isAuthorized()) return true;

    try {
      final requested = await _plugin.requestPermissions();
      if (requested.isSuccess && requested.data == true) return true;
    } catch (_) {}

    try {
      if ((await Permission.calendarFullAccess.request()).isGranted) {
        return true;
      }
      if ((await Permission.calendarWriteOnly.request()).isGranted) {
        return true;
      }
    } catch (_) {}

    return false;
  }

  @override
  Future<List<CalendarInfo>> writableCalendars() async {
    if (!await authorize()) return const [];
    try {
      final result = await _plugin.retrieveCalendars();
      if (result.isSuccess && result.data != null) {
        return [
          for (final cal in result.data!)
            if (cal.isReadOnly == false && cal.id != null)
              CalendarInfo(
                id: cal.id!,
                name: cal.name ?? 'Unnamed calendar',
                accountName: cal.accountName,
                isGoogle: _isGoogle(cal),
                colorArgb: cal.color,
              ),
        ];
      }
    } catch (e) {
      debugPrint('DeviceCalendarBackend: retrieveCalendars failed: $e');
    }
    return const [];
  }

  static bool _isGoogle(Calendar cal) =>
      cal.accountType?.toLowerCase().contains('google') == true ||
      cal.accountName?.contains('@') == true;

  /// "Herculex Training" if it exists; otherwise create it, falling back to
  /// a Google-account calendar, the default one, then any writable one.
  @override
  Future<String> resolveDefaultCalendar() async {
    final result = await _plugin.retrieveCalendars();
    if (!result.isSuccess || result.data == null) {
      throw StateError('Could not read calendars; sync stopped.');
    }
    final cals = result.data!;
    final writable = cals.where((c) => c.isReadOnly == false && c.id != null);

    final existing = writable.firstWhereOrNull(
      (c) => c.name == herculexCalendarName,
    );
    if (existing != null) return existing.id!;

    final googleCal = writable.firstWhereOrNull(_isGoogle);
    try {
      final created = await _plugin.createCalendar(
        herculexCalendarName,
        calendarColor: Colors.deepPurple, // fixed-colour: calendar identity
        localAccountName: googleCal?.accountName ?? 'Herculex',
      );
      if (created.isSuccess && (created.data?.isNotEmpty ?? false)) {
        return created.data!;
      }
    } catch (e) {
      debugPrint('DeviceCalendarBackend: createCalendar failed: $e');
    }

    final fallback =
        googleCal ??
        writable.firstWhereOrNull((c) => c.isDefault == true) ??
        writable.firstOrNull;
    if (fallback != null) return fallback.id!;
    if (cals.isNotEmpty && cals.first.id != null) return cals.first.id!;
    throw StateError('No writable calendars found on device.');
  }

  @override
  Future<List<CalendarEventRecord>> events(
    String calendarId,
    DateTime from,
    DateTime to,
  ) async {
    final result = await _plugin.retrieveEvents(
      calendarId,
      RetrieveEventsParams(startDate: from, endDate: to),
    );
    if (!result.isSuccess || result.data == null) {
      throw StateError('Could not read calendar events; sync stopped.');
    }
    _lastRead.clear();
    return [
      for (final event in result.data!)
        if (event.eventId != null) _record(event),
    ];
  }

  CalendarEventRecord _record(Event event) {
    _lastRead[event.eventId!] = event;
    return CalendarEventRecord(
      id: event.eventId!,
      title: event.title,
      description: event.description,
      start: event.start,
      end: event.end,
      allDay: event.allDay ?? false,
    );
  }

  @override
  Future<String> createEvent(
    String calendarId,
    CalendarEventDraft draft,
  ) async {
    final event = _apply(Event(calendarId, allDay: false), draft);
    final result = await _plugin.createOrUpdateEvent(event);
    final id = result?.data;
    if (result?.isSuccess != true || id == null) {
      throw StateError('Could not create calendar event.');
    }
    event.eventId ??= id;
    _lastRead[id] = event;
    return id;
  }

  @override
  Future<void> updateEvent(
    String calendarId,
    String eventId,
    CalendarEventDraft draft,
  ) async {
    final event = _apply(
      _lastRead[eventId] ?? Event(calendarId, eventId: eventId),
      draft,
    );
    final result = await _plugin.createOrUpdateEvent(event);
    if (result?.isSuccess != true) {
      throw StateError('Could not update calendar event.');
    }
  }

  @override
  Future<void> deleteEvent(String calendarId, String eventId) async {
    final result = await _plugin.deleteEvent(calendarId, eventId);
    if (!result.isSuccess || result.data != true) {
      throw StateError('Could not delete calendar event.');
    }
    _lastRead.remove(eventId);
  }

  static Event _apply(Event event, CalendarEventDraft draft) => event
    ..title = draft.title
    ..description = draft.description
    ..start = tz.TZDateTime.from(draft.start, tz.local)
    ..end = tz.TZDateTime.from(draft.end, tz.local)
    ..allDay = false;
}
