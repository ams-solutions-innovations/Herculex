// The alarm is set only by an explicit call, replaced by the next one, and
// taken back with its wind-down reminder.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/features/notifications/application/notification_settings_provider.dart';
import 'package:herculex/features/sleep/application/wake_alarm_providers.dart';
import 'package:herculex/features/sleep/data/bedtime_reminder_scheduler.dart';
import 'package:herculex/features/sleep/data/wake_alarm_store.dart';
import 'package:herculex/features/sleep/domain/sleep_check_in_notification.dart';
import 'package:herculex/features/sleep/domain/wake_alarm.dart';
import 'package:herculex/services/platform/alarm_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../../support/fake_clock.dart';
import '../notifications/notification_schedulers_test.dart'
    show FakeLocalNotificationsPlugin;

class _FakeAlarmService implements AlarmService {
  AlarmOutcome outcome = AlarmOutcome.set;
  final requests = <AlarmRequest>[];
  var cancels = 0;

  @override
  Future<AlarmKind> kind() async => AlarmKind.alarm;

  @override
  Future<AlarmAccess> access() async => AlarmAccess.granted;

  @override
  Future<AlarmAccess> requestAccess() async => AlarmAccess.granted;

  @override
  Future<AlarmOutcome> schedule(AlarmRequest request) async {
    requests.add(request);
    return outcome;
  }

  @override
  Future<void> cancel() async => cancels++;

  @override
  Future<String?> takeOpenedPayload() async => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tz.initializeTimeZones();
  tz.setLocalLocation(tz.getLocation('UTC'));

  final now = DateTime(2026, 12, 20, 21);
  late _FakeAlarmService service;
  late FakeLocalNotificationsPlugin plugin;
  late ProviderContainer container;

  Future<void> start({Map<String, Object> prefs = const {}}) async {
    SharedPreferences.setMockInitialValues(prefs);
    service = _FakeAlarmService();
    plugin = FakeLocalNotificationsPlugin();
    container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(
          await SharedPreferences.getInstance(),
        ),
        clockProvider.overrideWithValue(FakeClock(now)),
        alarmServiceProvider.overrideWithValue(service),
        localNotificationsPluginProvider.overrideWithValue(plugin),
      ],
    );
    addTearDown(container.dispose);
  }

  Future<AlarmOutcome> set({
    DateTime? alarm,
    DateTime? windDownAt,
    WakeAlarmMode mode = WakeAlarmMode.recommended,
  }) => container
      .read(wakeAlarmProvider.notifier)
      .set(
        alarm: alarm ?? DateTime(2026, 12, 21, 6, 30),
        mode: mode,
        title: 'Wake up',
        body: 'How did you sleep?',
        openLabel: 'Rate your sleep',
        windDownAt: windDownAt,
        windDownBody: 'Bed by 22:45',
        tintHex: '#112233',
      );

  test('nothing is set until the person sets it', () async {
    await start();
    expect(container.read(wakeAlarmProvider), isNull);
    expect(service.requests, isEmpty);
    expect(plugin.scheduledCalls, isEmpty);
  });

  test('setting it asks the phone and remembers it', () async {
    await start();
    expect(await set(), AlarmOutcome.set);

    final request = service.requests.single;
    expect(request.at, DateTime(2026, 12, 21, 6, 30));
    expect(request.title, 'Wake up');
    expect(request.tintHex, '#112233');
    // Stopping it opens the check-in for the morning it wakes the person.
    expect(request.payload, sleepCheckInPayload('2026-12-21'));
    expect(container.read(wakeAlarmProvider)?.mode, WakeAlarmMode.recommended);
    expect(
      container.read(wakeAlarmStoreProvider).read(now)?.alarm,
      DateTime(2026, 12, 21, 6, 30),
    );
  });

  test('the next alarm replaces the first', () async {
    await start();
    await set();
    await set(alarm: DateTime(2026, 12, 21, 7), mode: WakeAlarmMode.own);

    expect(service.requests, hasLength(2));
    expect(container.read(wakeAlarmProvider)?.alarm, DateTime(2026, 12, 21, 7));
    expect(container.read(wakeAlarmProvider)?.mode, WakeAlarmMode.own);
  });

  test('an alarm with a wind-down reminder sets both in one go', () async {
    await start();
    await set(windDownAt: DateTime(2026, 12, 20, 22));

    final call = plugin.scheduledCalls.single;
    expect(call['id'], BedtimeReminderScheduler.notifId);
    expect(call['body'], 'Bed by 22:45');
    expect(
      container.read(wakeAlarmProvider)?.windDownAt,
      DateTime(2026, 12, 20, 22),
    );
  });

  test('without asking for it, no wind-down reminder is touched', () async {
    await start();
    await set();
    expect(plugin.scheduledCalls, isEmpty);
    expect(plugin.cancelledIds, isEmpty);
    await container.read(wakeAlarmProvider.notifier).clear();
    expect(plugin.cancelledIds, isEmpty);
  });

  test('taking it back cancels the alarm and its wind-down reminder', () async {
    await start();
    await set(windDownAt: DateTime(2026, 12, 20, 22));
    await container.read(wakeAlarmProvider.notifier).clear();

    expect(service.cancels, 1);
    expect(plugin.cancelledIds, contains(BedtimeReminderScheduler.notifId));
    expect(container.read(wakeAlarmProvider), isNull);
    expect(container.read(wakeAlarmStoreProvider).read(now), isNull);
  });

  test('a refusal leaves nothing set', () async {
    await start();
    await set();
    service.outcome = AlarmOutcome.refused;

    expect(await set(alarm: DateTime(2026, 12, 21, 7)), AlarmOutcome.refused);
    expect(container.read(wakeAlarmProvider), isNull);
    expect(container.read(wakeAlarmStoreProvider).read(now), isNull);
  });

  test('an approximate alarm is still set, and says so', () async {
    await start();
    service.outcome = AlarmOutcome.setApproximately;
    expect(await set(), AlarmOutcome.setApproximately);
    expect(container.read(wakeAlarmProvider), isNotNull);
  });

  test('an alarm set before a restart is still there', () async {
    await start(
      prefs: {
        WakeAlarmStore.key:
            '{"alarm":${DateTime(2026, 12, 21, 6, 30).millisecondsSinceEpoch},'
            '"mode":"own"}',
      },
    );
    expect(container.read(wakeAlarmProvider)?.mode, WakeAlarmMode.own);
  });

  test('an alarm that already went off is not carried over', () async {
    await start(
      prefs: {
        WakeAlarmStore.key:
            '{"alarm":${DateTime(2026, 12, 20, 6, 30).millisecondsSinceEpoch},'
            '"mode":"own"}',
      },
    );
    expect(container.read(wakeAlarmProvider), isNull);
  });

  test('the time the person picked is remembered for the picker', () async {
    await start();
    await container.read(wakeAlarmProvider.notifier).rememberOwnTime(400);
    expect(container.read(wakeAlarmStoreProvider).ownMinuteOfDay, 400);
  });
}
