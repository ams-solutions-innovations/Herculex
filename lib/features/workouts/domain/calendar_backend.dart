/// A calendar that workouts can be written to.
class CalendarInfo {
  const CalendarInfo({
    required this.id,
    required this.name,
    this.accountName,
    this.isGoogle = false,
    this.colorArgb,
  });

  final String id;
  final String name;
  final String? accountName;
  final bool isGoogle;
  final int? colorArgb;
}

/// One calendar event, as the sync sees it — whichever calendar it lives in.
class CalendarEventRecord {
  const CalendarEventRecord({
    required this.id,
    this.title,
    this.description,
    this.start,
    this.end,
    this.allDay = false,
  });

  final String id;
  final String? title;
  final String? description;
  final DateTime? start;
  final DateTime? end;

  /// Someone turned the event into an all-day one: its date still counts,
  /// its (midnight) time does not.
  final bool allDay;
}

/// What the sync writes: a timed event.
class CalendarEventDraft {
  const CalendarEventDraft({
    required this.title,
    required this.description,
    required this.start,
    required this.end,
  });

  final String title;
  final String description;
  final DateTime start;
  final DateTime end;
}

/// The user has to connect (or reconnect) the calendar account before the
/// sync can go on — a revoked grant, a missing scope.
class CalendarAuthException implements Exception {
  const CalendarAuthException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Where workouts are written: a calendar on the device, or Google Calendar
/// over its REST API.
///
/// Every method throws when the calendar cannot be reached. A failed read in
/// particular must never look like an empty calendar: the sync would take
/// every workout for new and write it a second time.
abstract interface class CalendarBackend {
  /// Short name for messages, e.g. "Google Calendar".
  String get label;

  /// Whether calendar access is already granted, without asking.
  Future<bool> isAuthorized();

  /// Asks the user for access when needed. True once it is granted.
  Future<bool> authorize();

  /// Calendars Herculex may write to.
  Future<List<CalendarInfo>> writableCalendars();

  /// The calendar used when the user picked none: a dedicated
  /// "Herculex Training" calendar, created on first use.
  Future<String> resolveDefaultCalendar();

  Future<List<CalendarEventRecord>> events(
    String calendarId,
    DateTime from,
    DateTime to,
  );

  /// Returns the new event's id.
  Future<String> createEvent(String calendarId, CalendarEventDraft draft);

  Future<void> updateEvent(
    String calendarId,
    String eventId,
    CalendarEventDraft draft,
  );

  Future<void> deleteEvent(String calendarId, String eventId);
}

/// Name of the calendar Herculex creates for its workouts.
const herculexCalendarName = 'Herculex Training';
