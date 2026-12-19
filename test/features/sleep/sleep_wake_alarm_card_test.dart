// The wake-up card under Tonight: a recommended time, or one the person
// picks with feedback on their cycles. Nothing is set until the button.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/features/notifications/application/notification_settings_provider.dart';
import 'package:herculex/features/sleep/application/wake_alarm_providers.dart';
import 'package:herculex/features/sleep/domain/intelligence/tonight_outlook.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';
import 'package:herculex/features/sleep/domain/wake_time_recommender.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_cycle_waves.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_wake_alarm_card.dart';
import 'package:herculex/services/platform/alarm_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../../support/fake_alarm_service.dart';
import '../../support/fake_clock.dart';
import '../../support/fixed_sleep_day.dart';
import '../../support/sleep_page_harness.dart';
import '../../support/sleep_report_fixture.dart';
import '../notifications/notification_schedulers_test.dart'
    show FakeLocalNotificationsPlugin;

/// 21:00 on the evening of [sleepPageDay].
final _now = DateTime(2026, 12, 9, 21);

TonightOutlook _outlook() => TonightOutlook(
  exposuresToday: const {},
  expected: const [],
  research: const [],
  suggestedBedtime: DateTime(2026, 12, 9, 22, 45),
  debtHours: 0,
  suggestions: const [],
);

/// Bed 22:45, asleep 23:00, five cycles, alarm 06:30.
WakeRecommendation _rec() => recommendWake(
  wakeBy: DateTime(2026, 12, 10, 6, 30),
  kind: WakeAnchorKind.firstEvent,
  needHours: 7,
  debtHours: 0,
  latencyMin: 15,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tz.initializeTimeZones();
  tz.setLocalLocation(tz.getLocation('UTC'));

  late SharedPreferences prefs;
  late FakeLocalNotificationsPlugin plugin;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    plugin = FakeLocalNotificationsPlugin();
  });

  Future<ProviderContainer> pump(
    WidgetTester tester,
    FakeAlarmService service, {
    WakeRecommendation? rec,
    bool withRec = true,
  }) async {
    final container = await pumpSleepPage(
      tester,
      prefs: prefs,
      record: SleepRecord.fromHours(dateIso: sleepPageIso, totalHours: 7),
      report: buildSleepReport(outlook: _outlook()),
      overrides: [
        clockProvider.overrideWithValue(FakeClock(_now)),
        fixedSleepDayAt(_now),
        alarmServiceProvider.overrideWithValue(service),
        wakeRecommendationProvider.overrideWith(
          (ref) async => withRec ? (rec ?? _rec()) : null,
        ),
        localNotificationsPluginProvider.overrideWithValue(plugin),
      ],
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    return container;
  }

  /// Lets the "set" notice run out too, so no timer outlives the test.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(seconds: 12));
  }

  Future<void> tapSet(WidgetTester tester, [String label = 'Set alarm']) async {
    final button = find.widgetWithText(FilledButton, label);
    await tester.ensureVisible(button);
    await tester.tap(button);
    await settle(tester);
  }

  /// Taps the waves where the handle would sit [minutes] after falling asleep.
  Future<void> tapWavesAt(WidgetTester tester, int minutes) async {
    final rect = tester.getRect(find.byType(SleepCycleWaves));
    await tester.tapAt(
      Offset(
        rect.left + rect.width * minutes / SleepCycleWaves.maxMinutes,
        rect.center.dy,
      ),
    );
    await tester.pump();
  }

  group('recommended', () {
    testWidgets('shows tonight\'s alarm and sets nothing until asked', (
      tester,
    ) async {
      final service = FakeAlarmService();
      await pump(tester, service);

      expect(find.byType(SleepWakeAlarmCard), findsOneWidget);
      expect(find.text('06:30'), findsOneWidget);
      expect(find.text('Bed 22:45 · asleep 23:00'), findsOneWidget);
      expect(find.textContaining('5 cycles'), findsOneWidget);
      expect(find.text('Set alarm'), findsOneWidget);
      expect(service.requests, isEmpty);
      expect(plugin.scheduledCalls, isEmpty);
    });

    testWidgets('Set alarm sets it, with the wind-down reminder', (
      tester,
    ) async {
      final service = FakeAlarmService();
      final container = await pump(tester, service);

      await tapSet(tester);

      final request = service.requests.single;
      expect(request.at, DateTime(2026, 12, 10, 6, 30));
      expect(request.payload, 'sleep_check_in:2026-12-10');
      expect(request.title, 'Wake up');
      expect(request.tintHex, matches(RegExp(r'^#[0-9a-f]{6}$')));
      expect(
        container.read(wakeAlarmProvider)?.alarm,
        DateTime(2026, 12, 10, 6, 30),
      );
      final windDown = plugin.scheduledCalls.single;
      expect(windDown['id'], 4102);
      expect(windDown['body'], 'Bed by 22:45');
      expect(find.textContaining('Alarm set for 06:30.'), findsOneWidget);
      expect(find.text('Change alarm'), findsOneWidget);
    });

    testWidgets('without the wind-down box ticked, only the alarm is set', (
      tester,
    ) async {
      final service = FakeAlarmService();
      await pump(tester, service);
      expect(find.text('Remind me to wind down at 22:00'), findsOneWidget);

      await tester.tap(find.byType(CheckboxListTile));
      await tester.pump();
      await tapSet(tester);

      expect(service.requests, hasLength(1));
      expect(plugin.scheduledCalls, isEmpty);
    });

    testWidgets('taking it back cancels the alarm and its reminder', (
      tester,
    ) async {
      final service = FakeAlarmService();
      final container = await pump(tester, service);
      await tapSet(tester);

      await tester.tap(find.text('Take it back'));
      await settle(tester);

      expect(service.cancels, 1);
      expect(plugin.cancelledIds, contains(4102));
      expect(container.read(wakeAlarmProvider), isNull);
      expect(find.text('Set alarm'), findsOneWidget);
      expect(find.text('Take it back'), findsNothing);
    });
  });

  group('the phone has not agreed yet', () {
    testWidgets('Continue asks once, and the alarm is set after a yes', (
      tester,
    ) async {
      final service = FakeAlarmService(granted: false);
      await pump(tester, service);

      await tapSet(tester);
      expect(find.text('Continue'), findsOneWidget);
      // One way forward, and no way out offered on the screen.
      expect(find.text('Not now'), findsNothing);
      expect(find.text('Skip'), findsNothing);
      expect(service.requests, isEmpty);

      await tester.tap(find.text('Continue'));
      await settle(tester);

      expect(service.accessRequests, 1);
      expect(service.requests, hasLength(1));
    });

    testWidgets('a no leaves nothing set and nothing blocked', (tester) async {
      final service = FakeAlarmService(granted: false, grantsOnRequest: false);
      final container = await pump(tester, service);

      await tapSet(tester);
      await tester.tap(find.text('Continue'));
      await settle(tester);

      expect(service.requests, isEmpty);
      expect(container.read(wakeAlarmProvider), isNull);
      // The page is still usable.
      expect(find.text('Set alarm'), findsOneWidget);
    });
  });

  group('this phone only reminds', () {
    testWidgets('says so plainly, and calls it a reminder', (tester) async {
      await pump(tester, FakeAlarmService(alarmKind: AlarmKind.reminder));

      expect(
        find.text(
          "Won't ring if your phone is on silent. Set a clock alarm too.",
        ),
        findsOneWidget,
      );
      expect(find.text('WAKE-UP REMINDER'), findsOneWidget);
      expect(find.text('Set reminder'), findsOneWidget);
      expect(find.text('Set alarm'), findsNothing);
    });

    testWidgets('a phone that rings does not say it', (tester) async {
      await pump(tester, FakeAlarmService());
      expect(find.textContaining("Won't ring"), findsNothing);
      expect(find.text('WAKE UP'), findsOneWidget);
    });

    testWidgets('a build without alarms has no card', (tester) async {
      await pump(tester, FakeAlarmService(alarmKind: AlarmKind.none));
      expect(find.byType(SleepWakeAlarmCard), findsNothing);
    });
  });

  group('my own', () {
    Future<void> openOwn(WidgetTester tester) async {
      await tester.tap(find.text('My own'));
      await tester.pump();
    }

    testWidgets('starts on the recommended time and says it fits', (
      tester,
    ) async {
      await pump(tester, FakeAlarmService());
      await openOwn(tester);

      expect(find.text('06:30'), findsOneWidget);
      expect(
        find.text('That ends a full cycle. Waking then is usually easier.'),
        findsOneWidget,
      );
    });

    testWidgets('a time mid-cycle names the ones that fit better', (
      tester,
    ) async {
      await pump(tester, FakeAlarmService());
      await openOwn(tester);

      await tapWavesAt(tester, 480);

      expect(find.text('07:00'), findsOneWidget);
      expect(
        // 08:00 is past the 06:30 deadline, so only the earlier one is offered.
        find.textContaining('That cuts your last cycle. 06:30 fits better.'),
        findsOneWidget,
      );
    });

    testWidgets('sets the time that was picked, as the person\'s own', (
      tester,
    ) async {
      final service = FakeAlarmService();
      final container = await pump(tester, service);
      await openOwn(tester);
      await tapWavesAt(tester, 480);

      await tapSet(tester);

      expect(service.requests.single.at, DateTime(2026, 12, 10, 7));
      expect(container.read(wakeAlarmProvider)?.mode.name, 'own');
      // The picker opens there next time.
      expect(container.read(wakeAlarmStoreProvider).ownMinuteOfDay, 7 * 60);
    });

    testWidgets('lands on a cycle end with one haptic, not one per move', (
      tester,
    ) async {
      final haptics = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            haptics.add(call.arguments as String);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await pump(tester, FakeAlarmService());
      await openOwn(tester);
      haptics.clear();

      await tapWavesAt(tester, 448);
      expect(haptics, ['HapticFeedbackType.selectionClick']);

      await tapWavesAt(tester, 452);
      expect(haptics, hasLength(1));

      await tapWavesAt(tester, 300);
      expect(haptics, hasLength(1));
    });

    testWidgets('a time that cuts the cycle is lit in the warning colour', (
      tester,
    ) async {
      await pump(tester, FakeAlarmService());
      await openOwn(tester);
      expect(
        tester.widget<SleepCycleWaves>(find.byType(SleepCycleWaves)).warn,
        isFalse,
      );

      await tapWavesAt(tester, 480);

      expect(
        tester.widget<SleepCycleWaves>(find.byType(SleepCycleWaves)).warn,
        isTrue,
      );
    });

    testWidgets('can be stepped by a screen reader, five minutes at a time', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pump(tester, FakeAlarmService());
      await openOwn(tester);

      final node = tester.getSemantics(find.bySemanticsLabel('Alarm time'));
      expect(node.value, '06:30');
      expect(node.increasedValue, '06:35');
      expect(node.decreasedValue, '06:25');

      tester.semantics.increase(find.semantics.byLabel('Alarm time'));
      await tester.pump();
      expect(find.text('06:35'), findsOneWidget);
      handle.dispose();
    });
  });

  group('with no recommendation', () {
    testWidgets('there is only your own time, and it says why', (tester) async {
      await pump(tester, FakeAlarmService(), withRec: false);

      expect(find.text('Recommended'), findsNothing);
      expect(
        find.textContaining('Nothing to base a recommendation on yet'),
        findsOneWidget,
      );
      // In bed now, asleep 15 minutes later, 7h 30m after that.
      expect(find.text('04:45'), findsOneWidget);
      expect(find.text('Bed 21:00 · asleep 21:15'), findsOneWidget);
    });
  });
}
