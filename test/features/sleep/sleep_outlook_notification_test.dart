import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/notifications/application/notification_settings_provider.dart';
import 'package:herculex/features/notifications/data/notification_sync_service.dart';
import 'package:herculex/features/notifications/domain/notification_settings.dart';
import 'package:herculex/features/sleep/application/sleep_outlook_scheduling.dart';
import 'package:herculex/features/sleep/data/sleep_outlook_notification_scheduler.dart';
import 'package:herculex/features/sleep/domain/intelligence/day_exposure.dart';
import 'package:herculex/features/sleep/domain/intelligence/personal_patterns.dart';
import 'package:herculex/features/sleep/domain/intelligence/tonight_outlook.dart';
import 'package:herculex/features/sleep/domain/sleep_outlook_notification_payload.dart';
import 'package:herculex/services/platform/workout_notification_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../../support/fake_clock.dart';
import '../../support/test_database.dart';
import '../notifications/notification_schedulers_test.dart'
    show FakeLocalNotificationsPlugin;

PersonalPattern _pattern() => const PersonalPattern(
  exposure: DayExposure.alcohol,
  outcome: PatternOutcome.sleepingHr,
  nWith: 8,
  nWithout: 40,
  medianWith: 58,
  medianWithout: 52,
  delta: 6,
  effectMads: 2.1,
  consistency: 0.75,
  nOnEffectSide: 6,
  pValue: 0.01,
  strength: PatternStrength.consistent,
);

TonightOutlook _outlook({
  List<PersonalPattern> expected = const [],
  DateTime? bedtime,
}) => TonightOutlook(
  exposuresToday: const {},
  expected: expected,
  research: const [],
  suggestedBedtime: bedtime,
  debtHours: 0,
  suggestions: const [],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tz.initializeTimeZones();
  tz.setLocalLocation(tz.getLocation('UTC'));

  final now = DateTime(2026, 12, 9, 16);
  late FakeLocalNotificationsPlugin plugin;
  late SleepOutlookNotificationScheduler scheduler;

  setUp(() {
    plugin = FakeLocalNotificationsPlugin();
    scheduler = SleepOutlookNotificationScheduler(plugin);
  });

  Future<void> run({
    bool enabled = true,
    TonightOutlook? outlook,
    DateTime? usualBedtime,
    DateTime? at,
    bool use24h = true,
  }) => scheduler.reschedule(
    enabled: enabled,
    outlook: outlook,
    usualBedtime: usualBedtime,
    now: at ?? now,
    use24h: use24h,
  );

  test('schedules two hours before the usual bedtime', () async {
    await run(usualBedtime: DateTime(2026, 12, 9, 23, 15));

    expect(plugin.scheduledCalls, hasLength(1));
    final call = plugin.scheduledCalls.single;
    expect(call['id'], SleepOutlookNotificationScheduler.notifId);
    expect(call['title'], "Tonight's sleep outlook");
    expect(call['scheduledDate'], tz.TZDateTime(tz.local, 2026, 12, 9, 21, 15));
    expect(call['payload'], sleepOutlookNotificationPayload);
    // One alert for tonight, never a repeating schedule.
    expect(call['matchDateTimeComponents'], isNull);
  });

  test('a bedtime after midnight fires the evening before it', () async {
    await run(usualBedtime: DateTime(2026, 12, 10, 0, 30));

    expect(
      plugin.scheduledCalls.single['scheduledDate'],
      tz.TZDateTime(tz.local, 2026, 12, 9, 22, 30),
    );
  });

  test('falls back to 21:00', () async {
    await run();

    expect(
      plugin.scheduledCalls.single['scheduledDate'],
      tz.TZDateTime(tz.local, 2026, 12, 9, 21),
    );
  });

  test('does nothing when disabled', () async {
    await run(enabled: false, usualBedtime: DateTime(2026, 12, 9, 23));

    expect(plugin.scheduledCalls, isEmpty);
    expect(
      plugin.cancelledIds,
      contains(SleepOutlookNotificationScheduler.notifId),
    );
  });

  test('does nothing when the time has passed', () async {
    await run(at: DateTime(2026, 12, 9, 21, 30));

    expect(plugin.scheduledCalls, isEmpty);
  });

  test('clears an earlier alert before it schedules', () async {
    await run();

    expect(
      plugin.cancelledIds,
      contains(SleepOutlookNotificationScheduler.notifId),
    );
  });

  group('body', () {
    test('uses the first expected pattern', () async {
      await run(outlook: _outlook(expected: [_pattern()]));

      expect(
        plugin.scheduledCalls.single['body'],
        'After alcohol, your sleeping heart rate has been about 6 bpm higher '
        '(6 of 8 nights).',
      );
    });

    test('falls back to the suggested bedtime on the clock setting', () async {
      final outlook = _outlook(bedtime: DateTime(2026, 12, 9, 22, 30));

      await run(outlook: outlook);
      expect(plugin.scheduledCalls.last['body'], 'Aim for bed by 22:30.');

      await run(outlook: outlook, use24h: false);
      expect(plugin.scheduledCalls.last['body'], 'Aim for bed by 10:30 PM.');
    });

    test('says the outlook is ready when it has nothing specific', () async {
      await run();
      expect(
        plugin.scheduledCalls.last['body'],
        'Your sleep outlook for tonight is ready.',
      );

      await run(outlook: _outlook());
      expect(
        plugin.scheduledCalls.last['body'],
        'Your sleep outlook for tonight is ready.',
      );
    });
  });

  group('setting', () {
    test('is off by default and survives a save', () {
      expect(const NotificationSettings().sleepOutlookEnabled, isFalse);

      final saved = NotificationSettings.fromRawJson(
        const NotificationSettings(sleepOutlookEnabled: true).toRawJson(),
      );
      expect(saved.sleepOutlookEnabled, isTrue);
    });

    test('an older save without it reads as off', () {
      expect(
        NotificationSettings.fromJson(const {}).sleepOutlookEnabled,
        isFalse,
      );
    });
  });

  group('rescheduling', () {
    late AppDatabase db;
    late ProviderContainer container;
    late FakeLocalNotificationsPlugin fake;

    setUp(() async {
      db = await openTestDatabase();
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      fake = FakeLocalNotificationsPlugin();
      container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          sharedPreferencesProvider.overrideWithValue(prefs),
          clockProvider.overrideWithValue(FakeClock(now)),
          localNotificationsPluginProvider.overrideWithValue(fake),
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

    List<Map<String, dynamic>> alerts() => [
      for (final c in fake.scheduledCalls)
        if (c['id'] == SleepOutlookNotificationScheduler.notifId) c,
    ];

    test('is off until the setting is on', () async {
      await container.read(sleepOutlookRescheduleProvider)();

      expect(alerts(), isEmpty);
    });

    test(
      'turning the setting on sets tonight\'s alert, off clears it',
      () async {
        final notifier = container.read(notificationSettingsProvider.notifier);
        await notifier.setSleepOutlookEnabled(true);
        await container.read(sleepOutlookRescheduleProvider)();

        // No bedtime is known yet, so the alert falls back to 21:00.
        expect(alerts(), hasLength(1));
        expect(
          alerts().single['scheduledDate'],
          tz.TZDateTime(tz.local, 2026, 12, 9, 21),
        );

        await notifier.setSleepOutlookEnabled(false);
        fake.cancelledIds.clear();
        await container.read(sleepOutlookRescheduleProvider)();

        expect(alerts(), hasLength(1), reason: 'nothing new is scheduled');
        expect(
          fake.cancelledIds,
          contains(SleepOutlookNotificationScheduler.notifId),
        );
      },
    );

    test('the sync service follows the setting', () async {
      container.read(notificationSyncServiceProvider);

      await container
          .read(notificationSettingsProvider.notifier)
          .setSleepOutlookEnabled(true);
      for (var i = 0; i < 100 && alerts().isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }

      expect(alerts(), hasLength(1));
    });

    test('a tap on the alert is routed to the sleep page', () async {
      var opened = 0;
      WorkoutNotificationService.onSleepOutlookTap = () async => opened++;
      addTearDown(() => WorkoutNotificationService.onSleepOutlookTap = null);

      expect(
        await WorkoutNotificationService.dispatchSleepOutlookPayload(
          sleepOutlookNotificationPayload,
        ),
        isTrue,
      );
      expect(opened, 1);
      expect(
        await WorkoutNotificationService.dispatchSleepOutlookPayload(
          'weekly_report',
        ),
        isFalse,
      );
      expect(opened, 1);
    });
  });
}
