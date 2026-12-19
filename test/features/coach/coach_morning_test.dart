import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/coach/data/coach_story_notification_scheduler.dart';
import 'package:herculex/features/coach/data/coach_story_taps.dart';
import 'package:herculex/features/coach/domain/coach_story_notification.dart';
import 'package:herculex/features/notifications/application/notification_settings_provider.dart';
import 'package:herculex/features/notifications/data/notification_settings_repository.dart';
import 'package:herculex/features/sleep/application/sleep_check_in_scheduling.dart';
import 'package:herculex/features/sleep/domain/sleep_check_in_notification.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../../support/fake_clock.dart';
import '../../support/test_database.dart';
import '../notifications/notification_schedulers_test.dart'
    show FakeLocalNotificationsPlugin;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tz.initializeTimeZones();
  tz.setLocalLocation(tz.getLocation('UTC'));

  group('the story payload', () {
    test('carries the day and reads back', () {
      expect(coachStoryPayload('2026-12-15'), 'coach_story:2026-12-15');
      expect(
        coachStoryDateFromPayload(coachStoryPayload('2026-12-15')),
        '2026-12-15',
      );
    });

    test('is not mistaken for a check-in, or the other way round', () {
      expect(
        coachStoryDateFromPayload(sleepCheckInPayload('2026-12-15')),
        isNull,
      );
      expect(
        sleepCheckInDateFromPayload(coachStoryPayload('2026-12-15')),
        isNull,
      );
    });

    test('a payload with no date, or a bad one, is not a story', () {
      expect(coachStoryDateFromPayload(null), isNull);
      expect(coachStoryDateFromPayload('coach_story:'), isNull);
      expect(coachStoryDateFromPayload('coach_story:tomorrow'), isNull);
    });
  });

  group('one morning ping', () {
    test('the check-in is the ping whenever it is on', () {
      for (final story in [true, false]) {
        expect(
          morningPingFor(checkInEnabled: true, storyEnabled: story),
          MorningPing.checkIn,
        );
      }
    });

    test('the story goes out alone only when the check-in is off', () {
      expect(
        morningPingFor(checkInEnabled: false, storyEnabled: true),
        MorningPing.story,
      );
      expect(
        morningPingFor(checkInEnabled: false, storyEnabled: false),
        MorningPing.none,
      );
    });
  });

  group('scheduling the story', () {
    late FakeLocalNotificationsPlugin plugin;
    late CoachStoryNotificationScheduler scheduler;

    setUp(() {
      plugin = FakeLocalNotificationsPlugin();
      scheduler = CoachStoryNotificationScheduler(plugin);
    });

    test('at the morning time for the next seven mornings', () async {
      await scheduler.reschedule(
        enabled: true,
        minuteOfDay: 9 * 60 + 15,
        now: DateTime(2026, 12, 14, 6),
      );

      expect(plugin.scheduledCalls, hasLength(7));
      final first = plugin.scheduledCalls.first;
      final due = first['scheduledDate'] as tz.TZDateTime;
      expect((due.day, due.hour, due.minute), (14, 9, 15));
      expect(first['payload'], coachStoryPayload('2026-12-14'));
      expect({for (final c in plugin.scheduledCalls) c['id']}, hasLength(7));
    });

    test('says nothing about what the day holds', () async {
      await scheduler.reschedule(
        enabled: true,
        minuteOfDay: 9 * 60,
        now: DateTime(2026, 12, 14, 6),
      );

      final call = plugin.scheduledCalls.first;
      expect(call['title'], CoachStoryNotificationScheduler.title);
      expect(call['body'], CoachStoryNotificationScheduler.body);
    });

    test('a morning whose time has passed is left alone', () async {
      await scheduler.reschedule(
        enabled: true,
        minuteOfDay: 9 * 60,
        now: DateTime(2026, 12, 14, 10),
      );

      expect(plugin.scheduledCalls, hasLength(6));
    });

    test('switched off, it clears every morning and sets none', () async {
      await scheduler.reschedule(
        enabled: false,
        minuteOfDay: 9 * 60,
        now: DateTime(2026, 12, 14, 6),
      );

      expect(plugin.scheduledCalls, isEmpty);
      expect(plugin.cancelledIds, hasLength(7));
    });

    test('its ids do not touch the check-in or the bedtime reminder', () {
      final ids = {
        for (var i = 0; i < checkInDaysAhead; i++)
          CoachStoryNotificationScheduler.firstNotifId + i,
      };
      expect(ids.contains(4101), isFalse);
      expect(ids.contains(4102), isFalse);
      for (var i = 0; i < checkInDaysAhead; i++) {
        expect(ids.contains(4110 + i), isFalse);
      }
    });
  });

  group('the morning, from the settings', () {
    late AppDatabase db;
    late FakeLocalNotificationsPlugin plugin;
    late ProviderContainer container;

    setUp(() async {
      db = await openTestDatabase();
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      plugin = FakeLocalNotificationsPlugin();
      container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          sharedPreferencesProvider.overrideWithValue(prefs),
          clockProvider.overrideWithValue(FakeClock(DateTime(2026, 12, 14, 6))),
          localNotificationsPluginProvider.overrideWithValue(plugin),
          notificationSettingsProvider.overrideWith(
            (ref) => NotificationSettingsNotifier(
              ref.watch(notificationSettingsRepositoryProvider),
            ),
          ),
        ],
      );
    });

    tearDown(() async {
      container.dispose();
      await db.close();
    });

    Future<({int checkIns, int stories})> pings({
      required bool checkIn,
      required bool story,
    }) async {
      final settings = container.read(notificationSettingsProvider.notifier);
      await settings.setSleepCheckInEnabled(checkIn);
      await settings.setCoachStoryEnabled(story);
      plugin.scheduledCalls.clear();
      await container.read(sleepCheckInRescheduleProvider)();
      int count(String? Function(String) read) => plugin.scheduledCalls
          .where((c) => read(c['payload'] as String) != null)
          .length;
      return (
        checkIns: count(sleepCheckInDateFromPayload),
        stories: count(coachStoryDateFromPayload),
      );
    }

    test(
      'with the check-in on there is one ping a morning, and no story',
      () async {
        final sent = await pings(checkIn: true, story: true);

        expect(sent.checkIns, 7);
        expect(sent.stories, 0);
      },
    );

    test('with the check-in off the story is the ping', () async {
      final sent = await pings(checkIn: false, story: true);

      expect(sent.checkIns, 0);
      expect(sent.stories, 7);
    });

    test('with both off the morning is quiet', () async {
      final sent = await pings(checkIn: false, story: false);

      expect(sent.checkIns, 0);
      expect(sent.stories, 0);
    });

    test('turning the check-in back on takes the story ping away', () async {
      await pings(checkIn: false, story: true);
      plugin.cancelledIds.clear();

      final sent = await pings(checkIn: true, story: true);

      expect(sent.stories, 0);
      expect(
        plugin.cancelledIds.toSet(),
        containsAll([
          for (var i = 0; i < 7; i++)
            CoachStoryNotificationScheduler.firstNotifId + i,
        ]),
      );
    });
  });

  group('tapping the story', () {
    tearDown(() => CoachStoryTaps.onOpen = null);

    NotificationResponse tap(String? payload) => NotificationResponse(
      notificationResponseType: NotificationResponseType.selectedNotification,
      payload: payload,
    );

    test('opens it for that day', () async {
      String? opened;
      CoachStoryTaps.onOpen = (day) async => opened = day;

      final handled = await CoachStoryTaps.dispatch(
        tap(coachStoryPayload('2026-12-15')),
      );

      expect(handled, isTrue);
      expect(opened, '2026-12-15');
    });

    test('lets every other notification go by', () async {
      var opened = false;
      CoachStoryTaps.onOpen = (_) async => opened = true;

      final handled = await CoachStoryTaps.dispatch(
        tap(sleepCheckInPayload('2026-12-15')),
      );

      expect(handled, isFalse);
      expect(opened, isFalse);
    });

    test('is still handled when the app has not set a callback', () async {
      final handled = await CoachStoryTaps.dispatch(
        tap(coachStoryPayload('2026-12-15')),
      );

      expect(handled, isTrue);
    });
  });
}
