import 'dart:convert';

import 'package:herculex/features/workouts/domain/calendar_backend.dart';
import 'package:http/http.dart' as http;

/// OAuth access for the Google Calendar API.
abstract interface class GoogleCalendarAuth {
  /// An access token covering [GoogleCalendarBackend.scopes], or null when
  /// the user has to connect first. [interactive] may show Google's account
  /// picker and consent screen.
  Future<String?> accessToken({bool interactive = false});

  /// Forgets a token the API turned down, so the next call gets a new one.
  Future<void> invalidate(String token);
}

/// Google Calendar through its REST API (v3).
///
/// Workouts live in a calendar of their own, "Herculex Training", which the
/// app creates. The scopes only reach calendars the app made, so Herculex
/// never sees the user's other events.
class GoogleCalendarBackend implements CalendarBackend {
  GoogleCalendarBackend(
    this._auth, {
    http.Client? client,
    String? Function()? timeZone,
  }) : _client = client ?? http.Client(),
       _timeZone = timeZone ?? (() => null);

  static const scopes = [
    // Create calendars and manage their events — nothing else.
    'https://www.googleapis.com/auth/calendar.app.created',
    // Find "Herculex Training" again after a reinstall instead of making
    // a second one.
    'https://www.googleapis.com/auth/calendar.calendarlist.readonly',
  ];

  static final _api = Uri.parse('https://www.googleapis.com/calendar/v3/');

  final GoogleCalendarAuth _auth;
  final http.Client _client;

  /// IANA zone for new events and the new calendar, e.g. "Europe/Ljubljana".
  /// Without one, Google shows events in the calendar's own zone; the
  /// instant is exact either way.
  final String? Function() _timeZone;

  String? _calendarId;

  @override
  String get label => 'Google Calendar';

  @override
  Future<bool> isAuthorized() async => await _auth.accessToken() != null;

  @override
  Future<bool> authorize() async =>
      await _auth.accessToken(interactive: true) != null;

  /// Only the calendar Herculex made is writable with these scopes.
  @override
  Future<List<CalendarInfo>> writableCalendars() async => [
    CalendarInfo(
      id: await resolveDefaultCalendar(),
      name: herculexCalendarName,
      isGoogle: true,
    ),
  ];

  @override
  Future<String> resolveDefaultCalendar() async {
    final known = _calendarId;
    if (known != null) return known;

    // A calendar the user made by hand under the same name is listed too,
    // but these scopes cannot write to it — so each match is probed.
    for (final item in await _calendarList()) {
      if (item['summary'] != herculexCalendarName) continue;
      final id = item['id'] as String?;
      if (id != null && await _canUse(id)) return _calendarId = id;
    }

    final zone = _timeZone();
    final created = await _json(
      'POST',
      'calendars',
      body: {
        'summary': herculexCalendarName,
        'description': 'Workouts planned and logged in Herculex.',
        'timeZone': ?zone,
      },
    );
    return _calendarId = created['id'] as String;
  }

  Future<List<Map<String, dynamic>>> _calendarList() async {
    final items = <Map<String, dynamic>>[];
    String? page;
    do {
      final json = await _json(
        'GET',
        'users/me/calendarList',
        query: {'maxResults': '250', 'pageToken': ?page},
      );
      items.addAll((json['items'] as List? ?? const []).cast());
      page = json['nextPageToken'] as String?;
    } while (page != null);
    return items;
  }

  Future<bool> _canUse(String calendarId) async {
    final response = await _request(
      'GET',
      '${_calendarPath(calendarId)}/events',
      query: {'maxResults': '1'},
    );
    return response.statusCode == 200;
  }

  @override
  Future<List<CalendarEventRecord>> events(
    String calendarId,
    DateTime from,
    DateTime to,
  ) async {
    final records = <CalendarEventRecord>[];
    String? page;
    do {
      final json = await _json(
        'GET',
        '${_calendarPath(calendarId)}/events',
        query: {
          'timeMin': _rfc3339(from),
          'timeMax': _rfc3339(to),
          'singleEvents': 'true',
          'maxResults': '2500',
          'pageToken': ?page,
        },
      );
      for (final item in (json['items'] as List? ?? const [])) {
        final record = parseEvent((item as Map).cast());
        if (record != null) records.add(record);
      }
      page = json['nextPageToken'] as String?;
    } while (page != null);
    return records;
  }

  @override
  Future<String> createEvent(
    String calendarId,
    CalendarEventDraft draft,
  ) async {
    final json = await _json(
      'POST',
      '${_calendarPath(calendarId)}/events',
      body: _eventBody(draft),
    );
    return json['id'] as String;
  }

  /// A PATCH, so reminders and anything else the user added survive.
  @override
  Future<void> updateEvent(
    String calendarId,
    String eventId,
    CalendarEventDraft draft,
  ) => _json(
    'PATCH',
    '${_calendarPath(calendarId)}/events/${Uri.encodeComponent(eventId)}',
    body: _eventBody(draft),
  );

  /// Already gone (404, 410) counts as deleted.
  @override
  Future<void> deleteEvent(String calendarId, String eventId) => _json(
    'DELETE',
    '${_calendarPath(calendarId)}/events/${Uri.encodeComponent(eventId)}',
    alsoOk: const {404, 410},
  );

  /// One event from the API's JSON; null for a cancelled one.
  static CalendarEventRecord? parseEvent(Map<String, dynamic> item) {
    final id = item['id'] as String?;
    if (id == null || item['status'] == 'cancelled') return null;
    final start = (item['start'] as Map?)?.cast<String, dynamic>();
    final end = (item['end'] as Map?)?.cast<String, dynamic>();
    return CalendarEventRecord(
      id: id,
      title: item['summary'] as String?,
      description: item['description'] as String?,
      start: _time(start),
      end: _time(end),
      allDay: start?['date'] != null,
    );
  }

  static DateTime? _time(Map<String, dynamic>? time) {
    if (time == null) return null;
    final dateTime = time['dateTime'] as String?;
    if (dateTime != null) return DateTime.tryParse(dateTime)?.toLocal();
    // All-day: a plain date, read as local midnight.
    final date = time['date'] as String?;
    return date == null ? null : DateTime.tryParse(date);
  }

  Map<String, dynamic> _eventBody(CalendarEventDraft draft) {
    final zone = _timeZone();
    Map<String, String> time(DateTime t) => {
      'dateTime': _rfc3339(t),
      'timeZone': ?zone,
    };
    return {
      'summary': draft.title,
      'description': draft.description,
      'start': time(draft.start),
      'end': time(draft.end),
    };
  }

  static String _rfc3339(DateTime t) => DateTime.fromMillisecondsSinceEpoch(
    t.millisecondsSinceEpoch,
    isUtc: true,
  ).toIso8601String();

  static String _calendarPath(String calendarId) =>
      'calendars/${Uri.encodeComponent(calendarId)}';

  /// Sends one request with a fresh token, retrying once with a new token
  /// when the first is rejected.
  Future<http.Response> _request(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
  }) async {
    for (var attempt = 0; ; attempt++) {
      final token = await _auth.accessToken();
      if (token == null) {
        throw const CalendarAuthException(
          'Connect Google Calendar again to keep syncing.',
        );
      }
      final uri = _api.resolve(path);
      final request = http.Request(
        method,
        query == null ? uri : uri.replace(queryParameters: query),
      )..headers['Authorization'] = 'Bearer $token';
      if (body != null) {
        request
          ..headers['Content-Type'] = 'application/json'
          ..body = jsonEncode(body);
      }
      final response = await http.Response.fromStream(
        await _client.send(request),
      );
      if (response.statusCode == 401 && attempt == 0) {
        await _auth.invalidate(token);
        continue;
      }
      return response;
    }
  }

  Future<Map<String, dynamic>> _json(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
    Set<int> alsoOk = const {},
  }) async {
    final response = await _request(method, path, query: query, body: body);
    final status = response.statusCode;
    if (status >= 200 && status < 300) {
      return response.body.isEmpty
          ? const {}
          : (jsonDecode(response.body) as Map).cast<String, dynamic>();
    }
    if (alsoOk.contains(status)) return const {};
    throw _error(status, response.body);
  }

  static Object _error(int status, String body) {
    final reason = _errorReason(body);
    if (status == 401 ||
        reason == 'insufficientPermissions' ||
        reason == 'ACCESS_TOKEN_SCOPE_INSUFFICIENT') {
      return const CalendarAuthException(
        'Google Calendar access was removed. Connect it again in Settings.',
      );
    }
    // The app's Google Cloud project has the Calendar API switched off —
    // a setup step, not something the user can fix.
    if (reason == 'accessNotConfigured' || reason == 'SERVICE_DISABLED') {
      return StateError('Google Calendar is not enabled for this app yet.');
    }
    if (status == 429 ||
        reason == 'rateLimitExceeded' ||
        reason == 'userRateLimitExceeded') {
      return StateError('Google Calendar is busy. Try again in a minute.');
    }
    return StateError('Google Calendar request failed ($status).');
  }

  static String? _errorReason(String body) {
    try {
      final error = (jsonDecode(body) as Map)['error'] as Map?;
      final errors = error?['errors'] as List?;
      if (errors != null && errors.isNotEmpty) {
        return (errors.first as Map)['reason'] as String?;
      }
      final details = error?['details'] as List?;
      if (details != null && details.isNotEmpty) {
        return (details.first as Map)['reason'] as String?;
      }
    } catch (_) {}
    return null;
  }
}
