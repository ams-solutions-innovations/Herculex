import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/workouts/data/google_calendar_backend.dart';
import 'package:herculex/features/workouts/domain/calendar_backend.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _FakeAuth implements GoogleCalendarAuth {
  _FakeAuth([this.tokens = const ['token-1']]);

  final List<String?> tokens;
  final invalidated = <String>[];
  var _index = 0;

  @override
  Future<String?> accessToken({bool interactive = false}) async =>
      tokens[_index.clamp(0, tokens.length - 1)];

  @override
  Future<void> invalidate(String token) async {
    invalidated.add(token);
    _index++;
  }
}

/// Records every request and answers from [handler].
class _Api {
  _Api(this.handler);

  final http.Response Function(http.Request request) handler;
  final requests = <http.Request>[];

  late final client = MockClient((request) async {
    requests.add(request);
    return handler(request);
  });
}

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

void main() {
  const calendarsPath = '/calendar/v3/calendars';
  const listPath = '/calendar/v3/users/me/calendarList';

  group('resolveDefaultCalendar', () {
    test(
      'reuses its own calendar and skips a same-named one it cannot use',
      () async {
        final api = _Api((request) {
          if (request.url.path == listPath) {
            return _json({
              'items': [
                {'id': 'primary@gmail.com', 'summary': 'Me'},
                {'id': 'hand-made', 'summary': herculexCalendarName},
                {'id': 'ours@group', 'summary': herculexCalendarName},
              ],
            });
          }
          if (request.url.path == '$calendarsPath/hand-made/events') {
            return _json({
              'error': {
                'errors': [
                  {'reason': 'forbidden'},
                ],
              },
            }, 403);
          }
          return _json({'items': []});
        });
        final backend = GoogleCalendarBackend(_FakeAuth(), client: api.client);

        expect(await backend.resolveDefaultCalendar(), 'ours@group');
        expect(api.requests.where((r) => r.method == 'POST'), isEmpty);

        // Cached: no more requests the second time.
        final before = api.requests.length;
        expect(await backend.resolveDefaultCalendar(), 'ours@group');
        expect(api.requests, hasLength(before));
      },
    );

    test(
      'creates "Herculex Training" in the device zone when missing',
      () async {
        final api = _Api((request) {
          if (request.url.path == listPath) return _json({'items': []});
          if (request.method == 'POST' && request.url.path == calendarsPath) {
            return _json({'id': 'new@group'});
          }
          return http.Response('', 404);
        });
        final backend = GoogleCalendarBackend(
          _FakeAuth(),
          client: api.client,
          timeZone: () => 'Europe/Ljubljana',
        );

        expect(await backend.resolveDefaultCalendar(), 'new@group');
        final create = api.requests.last;
        expect(create.headers['Authorization'], 'Bearer token-1');
        final body = jsonDecode(create.body) as Map;
        expect(body['summary'], herculexCalendarName);
        expect(body['timeZone'], 'Europe/Ljubljana');
      },
    );
  });

  test('events: pages through, parses times, skips cancelled', () async {
    final api = _Api((request) {
      if (request.url.queryParameters['pageToken'] == null) {
        return _json({
          'items': [
            {
              'id': 'a',
              'summary': 'Push 💪',
              'description': '[herculex_workout_id:7]',
              'start': {'dateTime': '2026-11-26T09:00:00+01:00'},
              'end': {'dateTime': '2026-11-26T10:30:00+01:00'},
            },
            {'id': 'gone', 'status': 'cancelled'},
          ],
          'nextPageToken': 'p2',
        });
      }
      return _json({
        'items': [
          {
            'id': 'b',
            'start': {'date': '2026-11-27'},
            'end': {'date': '2026-11-28'},
          },
        ],
      });
    });
    final backend = GoogleCalendarBackend(_FakeAuth(), client: api.client);

    final events = await backend.events(
      'cal@group',
      DateTime.utc(2026, 11, 1),
      DateTime.utc(2026, 12, 1),
    );

    expect(events.map((e) => e.id), ['a', 'b']);
    expect(events.first.start!.toUtc(), DateTime.utc(2026, 11, 26, 8));
    expect(events.first.start!.isUtc, isFalse, reason: 'device-local');
    expect(events.first.allDay, isFalse);
    expect(events.last.allDay, isTrue);
    expect(events.last.start, DateTime(2026, 11, 27));

    final first = api.requests.first.url;
    expect(first.path, '$calendarsPath/cal%40group/events');
    expect(first.queryParameters['timeMin'], '2026-11-01T00:00:00.000Z');
    expect(first.queryParameters['singleEvents'], 'true');
    expect(api.requests.last.url.queryParameters['pageToken'], 'p2');
  });

  test('create, update (PATCH) and delete hit the event endpoints', () async {
    final api = _Api((request) {
      if (request.method == 'POST') return _json({'id': 'evt-1'});
      if (request.method == 'DELETE') return http.Response('', 410);
      return _json({'id': 'evt-1'});
    });
    final backend = GoogleCalendarBackend(_FakeAuth(), client: api.client);
    final draft = CalendarEventDraft(
      title: 'Legs 🦵',
      description: '[herculex_workout_id:3]',
      start: DateTime.utc(2026, 11, 26, 8),
      end: DateTime.utc(2026, 11, 26, 9, 30),
    );

    expect(await backend.createEvent('cal', draft), 'evt-1');
    await backend.updateEvent('cal', 'evt-1', draft);
    await backend.deleteEvent('cal', 'evt-1'); // 410: already gone is fine

    expect(api.requests.map((r) => r.method), ['POST', 'PATCH', 'DELETE']);
    expect(api.requests[1].url.path, '$calendarsPath/cal/events/evt-1');
    final body = jsonDecode(api.requests.first.body) as Map;
    expect(body['summary'], 'Legs 🦵');
    expect((body['start'] as Map)['dateTime'], '2026-11-26T08:00:00.000Z');
  });

  test('a rejected token is refreshed once and the request retried', () async {
    final api = _Api(
      (request) => request.headers['Authorization'] == 'Bearer stale'
          ? http.Response('', 401)
          : _json({'items': []}),
    );
    final auth = _FakeAuth(['stale', 'fresh']);
    final backend = GoogleCalendarBackend(auth, client: api.client);

    await backend.events('cal', DateTime.utc(2026), DateTime.utc(2027));

    expect(auth.invalidated, ['stale']);
    expect(api.requests, hasLength(2));
  });

  test('a missing scope asks for a reconnect', () async {
    final api = _Api(
      (_) => _json({
        'error': {
          'errors': [
            {'reason': 'insufficientPermissions'},
          ],
        },
      }, 403),
    );
    final backend = GoogleCalendarBackend(_FakeAuth(), client: api.client);

    await expectLater(
      backend.events('cal', DateTime.utc(2026), DateTime.utc(2027)),
      throwsA(isA<CalendarAuthException>()),
    );
  });

  test('a switched-off Calendar API says so', () async {
    final api = _Api(
      (_) => _json({
        'error': {
          'errors': [
            {'reason': 'accessNotConfigured'},
          ],
        },
      }, 403),
    );
    final backend = GoogleCalendarBackend(_FakeAuth(), client: api.client);

    await expectLater(
      backend.events('cal', DateTime.utc(2026), DateTime.utc(2027)),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          contains('not enabled'),
        ),
      ),
    );
  });

  test('no account means not authorized, with no request sent', () async {
    final api = _Api((_) => _json({}));
    final backend = GoogleCalendarBackend(
      _FakeAuth([null]),
      client: api.client,
    );

    expect(await backend.isAuthorized(), isFalse);
    await expectLater(
      backend.events('cal', DateTime.utc(2026), DateTime.utc(2027)),
      throwsA(isA<CalendarAuthException>()),
    );
    expect(api.requests, isEmpty);
  });
}
