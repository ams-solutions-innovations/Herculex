import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/notifications/application/notification_settings_provider.dart';
import 'package:herculex/features/notifications/data/notification_settings_repository.dart';
import 'package:herculex/features/notifications/data/notification_sync_service.dart';
import 'package:herculex/features/notifications/domain/notification_settings.dart';
import 'package:herculex/features/notifications/presentation/notification_settings_view.dart';
import 'package:herculex/features/sleep/application/sleep_check_in_scheduling.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/sleep/data/sleep_check_in_notification_scheduler.dart';
import 'package:herculex/features/sleep/data/sleep_check_in_repository.dart';
import 'package:herculex/features/sleep/data/sleep_check_in_taps.dart';
import 'package:herculex/features/sleep/domain/sleep_check_in.dart';
import 'package:herculex/features/sleep/domain/sleep_check_in_notification.dart';
import 'package:herculex/services/platform/workout_notification_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../../support/fake_clock.dart';
import '../../support/test_database.dart';
import '../notifications/notification_schedulers_test.dart'
    show FakeLocalNotificationsPlugin;

const _day = '2026-12-14';

NotificationResponse _response({String? actionId, String? payload}) =>
    NotificationResponse(
      notificationResponseType: actionId == null
          ? NotificationResponseType.selectedNotification
          : NotificationResponseType.selectedNotificationAction,
      actionId: actionId,
      payload: payload ?? sleepCheckInPayload(_day),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tz.initializeTimeZones();
  tz.setLocalLocation(tz.getLocation('UTC'));

  group('scheduling the question', () {
    late FakeLocalNotificationsPlugin plugin;
    late SleepCheckInNotificationScheduler scheduler;

    setUp(() {
      plugin = FakeLocalNotificationsPlugin();
      scheduler = SleepCheckInNotificationScheduler(plugin);
    });

    Future<void> run({
      bool enabled = true,
      DateTime? now,
      int minute = 9 * 60,
      Set<String> settled = const {},
      double? lastNightHours,
    }) => scheduler.reschedule(
      enabled: enabled,
      minuteOfDay: minute,
      isSettled: settled.contains,
      now: now ?? DateTime(2026, 12, 14, 6),
      lastNightHours: lastNightHours,
    );

    List<DateTime> due() => [
      for (final call in plugin.scheduledCalls)
        DateTime(
          (call['scheduledDate'] as tz.TZDateTime).year,
          (call['scheduledDate'] as tz.TZDateTime).month,
          (call['scheduledDate'] as tz.TZDateTime).day,
          (call['scheduledDate'] as tz.TZDateTime).hour,
          (call['scheduledDate'] as tz.TZDateTime).minute,
        ),
    ];

    test('at the chosen time for the next seven mornings', () async {
      await run(minute: 10 * 60 + 30);

      expect(due().first, DateTime(2026, 12, 14, 10, 30));
      expect(due().last, DateTime(2026, 12, 20, 10, 30));
      expect(due(), hasLength(7));
      expect({for (final c in plugin.scheduledCalls) c['id']}, hasLength(7));
      final first = plugin.scheduledCalls.first;
      expect(first['title'], 'Good morning. How did you sleep?');
      expect(first['body'], 'Rate it in 5 seconds.');
      expect(first['payload'], sleepCheckInPayload(_day));
    });

    test('offers the three answers on both platforms', () async {
      await run();

      final details =
          plugin.scheduledCalls.first['notificationDetails']
              as NotificationDetails;
      expect(details.android!.actions!.map((a) => a.title), [
        'Great',
        'Okay',
        'Rough',
      ]);
      expect(
        details.android!.actions!.every((a) => !a.showsUserInterface),
        isTrue,
      );
      expect(
        details.iOS!.categoryIdentifier,
        SleepCheckInNotificationScheduler.darwinCategory.identifier,
      );
      expect(
        SleepCheckInNotificationScheduler.darwinCategory.actions.map(
          (a) => (a.identifier, a.options.isEmpty),
        ),
        [for (final a in SleepCheckInAnswer.values) (a.actionId, true)],
      );
    });

    test('a morning keeps its id from one day to the next', () async {
      await run();
      final monday = {
        for (final c in plugin.scheduledCalls) c['payload']: c['id'],
      };
      plugin.scheduledCalls.clear();
      await run(now: DateTime(2026, 12, 15, 6));
      for (final c in plugin.scheduledCalls) {
        final before = monday[c['payload']];
        if (before != null) expect(c['id'], before);
      }
    });

    test('a rated or skipped morning is cleared, not asked', () async {
      await run(settled: {_day});

      expect(due().first, DateTime(2026, 12, 15, 9));
      expect(due(), hasLength(6));
      expect(plugin.cancelledIds, hasLength(1));
    });

    test('an unanswered question already on screen is left there', () async {
      await run(now: DateTime(2026, 12, 14, 10));

      expect(due().first, DateTime(2026, 12, 15, 9));
      expect(plugin.cancelledIds, isEmpty);
    });

    test('switched off clears all seven', () async {
      await run(enabled: false);

      expect(plugin.scheduledCalls, isEmpty);
      expect(plugin.cancelledIds.toSet(), hasLength(7));
    });

    test("today's question says what the watch measured, if known", () async {
      await run(lastNightHours: 7.2);

      expect(
        plugin.scheduledCalls.first['body'],
        'Your watch says 7h 12m. Rate it in 5 seconds.',
      );
      expect(plugin.scheduledCalls[1]['body'], 'Rate it in 5 seconds.');
    });
  });

  group('answering on the notification', () {
    late SharedPreferences prefs;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
    });

    final clock = FakeClock(DateTime(2026, 12, 15, 0, 5));

    test('saves under the day the question was about', () async {
      final handled = await handleSleepCheckInBackgroundTap(
        _response(actionId: SleepCheckInAnswer.rough.actionId),
        prefs,
        clock: clock,
      );

      expect(handled, isTrue);
      final saved = SleepCheckInRepository(prefs).forDate(_day)!;
      expect(saved.mood, SleepMood.poor);
      expect(saved.savedAt, DateTime(2026, 12, 15, 0, 5));
    });

    test('the handler the plugin calls in the background saves it', () async {
      await workoutNotificationTapBackground(
        _response(actionId: SleepCheckInAnswer.okay.actionId),
      );

      expect(SleepCheckInRepository(prefs).forDate(_day)!.mood, SleepMood.okay);
    });

    test('a plain tap saves nothing', () async {
      expect(
        await handleSleepCheckInBackgroundTap(_response(), prefs, clock: clock),
        isTrue,
      );
      expect(prefs.getKeys(), isEmpty);
    });

    test('other notifications are left alone', () async {
      final handled = await handleSleepCheckInBackgroundTap(
        _response(actionId: 'done', payload: 'supplement:creatine'),
        prefs,
        clock: clock,
      );
      expect(handled, isFalse);
    });

    test('with the app running, a tap opens and an answer saves', () async {
      final opened = <String>[];
      final answered = <(String, SleepMood)>[];
      SleepCheckInTaps.onOpen = (day) async => opened.add(day);
      SleepCheckInTaps.onAnswer = (day, mood) async =>
          answered.add((day, mood));
      addTearDown(() {
        SleepCheckInTaps.onOpen = null;
        SleepCheckInTaps.onAnswer = null;
      });

      expect(await SleepCheckInTaps.dispatch(_response()), isTrue);
      expect(
        await SleepCheckInTaps.dispatch(
          _response(actionId: SleepCheckInAnswer.great.actionId),
        ),
        isTrue,
      );
      expect(
        await SleepCheckInTaps.dispatch(_response(payload: 'sleep_outlook')),
        isFalse,
      );
      expect(opened, [_day]);
      expect(answered, [(_day, SleepMood.great)]);
    });
  });

  group('the setting', () {
    test('is on at 09:00 unless changed', () {
      final settings = NotificationSettings.fromRawJson('{}');
      expect(settings.sleepCheckInEnabled, isTrue);
      expect(settings.sleepCheckInTimeHHMM, '09:00');
    });

    test('a time after noon is stored as noon', () async {
      SharedPreferences.setMockInitialValues({});
      final repo = NotificationSettingsRepository(
        await SharedPreferences.getInstance(),
      );
      addTearDown(repo.dispose);
      final notifier = NotificationSettingsNotifier(repo);

      await notifier.setSleepCheckInTime('14:30');
      expect(repo.load().sleepCheckInTimeHHMM, '12:00');
      await notifier.setSleepCheckInTime('07:05');
      expect(repo.load().sleepCheckInTimeHHMM, '07:05');
    });

    testWidgets('the settings show the switch and its time', (tester) async {
      tester.view.physicalSize = const Size(1080, 4200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: NotificationSettingsView()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Morning check-in'), findsOneWidget);
      expect(find.text('Noon at the latest'), findsOneWidget);
      expect(find.text('09:00'), findsOneWidget);

      await container
          .read(notificationSettingsProvider.notifier)
          .setSleepCheckInEnabled(false);
      await tester.pumpAndSettle();
      // The morning story still needs a time while the check-in is off.
      expect(find.text('Morning story'), findsOneWidget);
      expect(find.text('Morning time'), findsOneWidget);

      await container
          .read(notificationSettingsProvider.notifier)
          .setCoachStoryEnabled(false);
      await tester.pumpAndSettle();
      expect(find.text('Noon at the latest'), findsNothing);
    });

    test('survives a save and load', () {
      final saved = const NotificationSettings().copyWith(
        sleepCheckInEnabled: false,
        sleepCheckInTimeHHMM: '11:15',
      );
      final read = NotificationSettings.fromRawJson(saved.toRawJson());
      expect(read.sleepCheckInEnabled, isFalse);
      expect(read.sleepCheckInTimeHHMM, '11:15');
    });

    test('the morning story is on unless it was switched off', () {
      expect(const NotificationSettings().coachStoryEnabled, isTrue);
      expect(NotificationSettings.fromJson(const {}).coachStoryEnabled, isTrue);
      final saved = const NotificationSettings().copyWith(
        coachStoryEnabled: false,
      );
      final read = NotificationSettings.fromRawJson(saved.toRawJson());
      expect(read.coachStoryEnabled, isFalse);
    });
  });

  group('rescheduling from what the app knows', () {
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
          // The real notifier would ask the system for permission.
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

    List<Map<String, dynamic>> today() => [
      for (final c in plugin.scheduledCalls)
        if (c['payload'] == sleepCheckInPayload(_day)) c,
    ];

    Future<void> reschedule() =>
        container.read(sleepCheckInRescheduleProvider)();

    Future<void> until(bool Function() done) async {
      for (var i = 0; i < 100 && !done(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    }

    test('asks at 09:00, with the night the watch recorded', () async {
      await container
          .read(sleepRepositoryProvider)
          .saveManualSleep(dateIso: _day, totalHours: 7.2);
      await reschedule();
      // Typed in by hand: the watch said nothing.
      expect(today().single['body'], 'Rate it in 5 seconds.');
      expect((today().single['scheduledDate'] as tz.TZDateTime).hour, 9);
    });

    test('nothing for a morning already rated', () async {
      await container
          .read(sleepCheckInRepositoryProvider)
          .saveMood(_day, SleepMood.okay, DateTime(2026, 12, 14, 6));
      await reschedule();

      expect(today(), isEmpty);
      expect(plugin.scheduledCalls, hasLength(6));
    });

    test('the sync service follows a rating and the chosen time', () async {
      container.read(notificationSyncServiceProvider);
      await container
          .read(notificationSettingsProvider.notifier)
          .setSleepCheckInTime('11:30');
      await until(() => today().isNotEmpty);
      expect((today().last['scheduledDate'] as tz.TZDateTime).hour, 11);

      plugin.cancelledIds.clear();
      await container
          .read(sleepCheckInRepositoryProvider)
          .saveMood(_day, SleepMood.great, DateTime(2026, 12, 14, 6));
      await until(() => plugin.cancelledIds.contains(today().last['id']));
      expect(plugin.cancelledIds, contains(today().last['id']));
    });
  });
}
