// The wake-up alarm: which way the phone rings, and what happens when the
// phone says no. The native AlarmKit side is replaced by a channel stub; the
// real thing is checked on the phone.

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/services/platform/alarm_kit_alarm_service.dart';
import 'package:herculex/services/platform/alarm_service.dart';
import 'package:herculex/services/platform/app_permissions.dart';
import 'package:herculex/services/platform/notification_alarm_service.dart';
import 'package:herculex/services/platform/platform_alarm_service.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class _Scheduled {
  _Scheduled(this.id, this.at, this.mode, this.details, this.payload);
  final int id;
  final tz.TZDateTime at;
  final AndroidScheduleMode mode;
  final NotificationDetails details;
  final String? payload;
}

class _FakePlugin extends Fake implements FlutterLocalNotificationsPlugin {
  final scheduled = <_Scheduled>[];
  final cancelled = <int>[];

  /// Modes the phone refuses.
  final refuse = <AndroidScheduleMode>{};

  @override
  Future<void> cancel(int id, {String? tag}) async => cancelled.add(id);

  @override
  Future<void> zonedSchedule(
    int id,
    String? title,
    String? body,
    tz.TZDateTime scheduledDate,
    NotificationDetails notificationDetails, {
    required AndroidScheduleMode androidScheduleMode,
    required UILocalNotificationDateInterpretation
    uiLocalNotificationDateInterpretation,
    DateTimeComponents? matchDateTimeComponents,
    String? payload,
  }) async {
    if (refuse.contains(androidScheduleMode)) {
      throw PlatformException(code: 'exact_alarms_not_permitted');
    }
    scheduled.add(
      _Scheduled(
        id,
        scheduledDate,
        androidScheduleMode,
        notificationDetails,
        payload,
      ),
    );
  }
}

class _FakePermissions implements AppPermissions {
  _FakePermissions({this.grantsOnRequest = true});

  bool granted = false;
  final bool grantsOnRequest;
  int requests = 0;

  @override
  List<AppPermission> get onboardingPermissions => const [];

  @override
  Future<bool> isGranted(AppPermission permission) async => granted;

  @override
  Future<bool> request(AppPermission permission) async {
    requests++;
    granted = grantsOnRequest;
    return granted;
  }
}

AlarmRequest _request([DateTime? at]) => AlarmRequest(
  at: at ?? DateTime(2026, 12, 21, 6, 30),
  title: 'Wake up',
  body: 'How did you sleep?',
  openLabel: 'Rate your sleep',
  payload: 'sleep_check_in:2026-12-21',
  tintHex: '#112233',
);

PlatformCapabilities _caps(TargetPlatform p) =>
    PlatformCapabilities(isWeb: false, platform: p);

NotificationAlarmService _service(
  _FakePlugin plugin,
  PlatformCapabilities caps, {
  _FakePermissions? permissions,
}) => NotificationAlarmService(
  plugin: plugin,
  capabilities: caps,
  permissions: permissions ?? _FakePermissions(),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tz.initializeTimeZones();
  tz.setLocalLocation(tz.getLocation('UTC'));

  group('NotificationAlarmService on Android', () {
    test('is an alarm-clock alarm on the alarm stream that repeats', () async {
      final plugin = _FakePlugin();
      final outcome = await _service(
        plugin,
        _caps(TargetPlatform.android),
      ).schedule(_request());

      expect(outcome, AlarmOutcome.set);
      final call = plugin.scheduled.single;
      expect(call.id, NotificationAlarmService.notifId);
      expect(call.mode, AndroidScheduleMode.alarmClock);
      expect(call.payload, 'sleep_check_in:2026-12-21');
      final android = call.details.android!;
      expect(android.category, AndroidNotificationCategory.alarm);
      expect(android.audioAttributesUsage, AudioAttributesUsage.alarm);
      expect(android.importance, Importance.max);
      // FLAG_INSISTENT: the sound repeats until it is dismissed.
      expect(android.additionalFlags, [4]);
      expect(android.timeoutAfter, const Duration(minutes: 10).inMilliseconds);
    });

    test('rings at the instant asked for, not at a wall-clock time', () async {
      final plugin = _FakePlugin();
      final at = DateTime.utc(2027, 3, 28, 5, 30);
      await _service(
        plugin,
        _caps(TargetPlatform.android),
      ).schedule(_request(at));
      expect(plugin.scheduled.single.at.toUtc(), at);
    });

    test('falls back to an approximate time when exact is refused', () async {
      final plugin = _FakePlugin()..refuse.add(AndroidScheduleMode.alarmClock);
      final outcome = await _service(
        plugin,
        _caps(TargetPlatform.android),
      ).schedule(_request());

      expect(outcome, AlarmOutcome.setApproximately);
      expect(
        plugin.scheduled.single.mode,
        AndroidScheduleMode.inexactAllowWhileIdle,
      );
    });

    test('is refused, not thrown, when the phone refuses both', () async {
      final plugin = _FakePlugin()
        ..refuse.addAll([
          AndroidScheduleMode.alarmClock,
          AndroidScheduleMode.inexactAllowWhileIdle,
        ]);
      final outcome = await _service(
        plugin,
        _caps(TargetPlatform.android),
      ).schedule(_request());

      expect(outcome, AlarmOutcome.refused);
      expect(plugin.scheduled, isEmpty);
    });

    test('replaces the earlier alarm', () async {
      final plugin = _FakePlugin();
      await _service(
        plugin,
        _caps(TargetPlatform.android),
      ).schedule(_request());
      expect(plugin.cancelled, [NotificationAlarmService.notifId]);
    });

    test('cancel clears it', () async {
      final plugin = _FakePlugin();
      await _service(plugin, _caps(TargetPlatform.android)).cancel();
      expect(plugin.cancelled, [NotificationAlarmService.notifId]);
    });

    test('is an alarm', () async {
      expect(
        await _service(_FakePlugin(), _caps(TargetPlatform.android)).kind(),
        AlarmKind.alarm,
      );
    });
  });

  group('NotificationAlarmService on iOS', () {
    test('is a reminder, and a plain notification', () async {
      final plugin = _FakePlugin();
      final service = _service(plugin, _caps(TargetPlatform.iOS));
      expect(await service.kind(), AlarmKind.reminder);

      expect(await service.schedule(_request()), AlarmOutcome.set);
      final call = plugin.scheduled.single;
      expect(call.details.iOS!.presentSound, isTrue);
      // No time-sensitive or critical level: those need an entitlement.
      expect(call.details.iOS!.interruptionLevel, isNull);
      expect(call.payload, 'sleep_check_in:2026-12-21');
    });
  });

  group('NotificationAlarmService elsewhere', () {
    test('a build that cannot set an alarm sets none', () async {
      final plugin = _FakePlugin();
      final service = _service(plugin, const PlatformCapabilities.web());
      expect(await service.kind(), AlarmKind.none);
      expect(await service.schedule(_request()), AlarmOutcome.refused);
      expect(plugin.scheduled, isEmpty);
    });
  });

  group('access', () {
    test('follows the notification permission', () async {
      final permissions = _FakePermissions();
      final service = _service(
        _FakePlugin(),
        _caps(TargetPlatform.android),
        permissions: permissions,
      );
      expect(await service.access(), AlarmAccess.notGranted);
      expect(await service.requestAccess(), AlarmAccess.granted);
      expect(await service.access(), AlarmAccess.granted);
      expect(permissions.requests, 1);
    });

    test('a refusal is an answer, not an error', () async {
      final service = _service(
        _FakePlugin(),
        _caps(TargetPlatform.iOS),
        permissions: _FakePermissions(grantsOnRequest: false),
      );
      expect(await service.requestAccess(), AlarmAccess.notGranted);
    });
  });

  group('AlarmKitAlarmService', () {
    const channel = MethodChannel('herculex/alarmkit');
    final calls = <MethodCall>[];

    void stub(Future<Object?> Function(MethodCall) handler) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) {
            calls.add(call);
            return handler(call);
          });
    }

    setUp(calls.clear);
    tearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );

    test('without the native side it is simply not supported', () async {
      final service = AlarmKitAlarmService();
      expect(await service.isSupported(), isFalse);
      expect(await service.kind(), AlarmKind.none);
      expect(await service.access(), AlarmAccess.notGranted);
      expect(await service.schedule(_request()), AlarmOutcome.refused);
    });

    test('asks once whether it is supported', () async {
      stub((_) async => true);
      final service = AlarmKitAlarmService();
      expect(await service.isSupported(), isTrue);
      expect(await service.isSupported(), isTrue);
      expect(await service.kind(), AlarmKind.alarm);
      expect(calls.where((c) => c.method == 'isSupported'), hasLength(1));
    });

    test('hands the native side everything it shows', () async {
      stub((_) async => true);
      final outcome = await AlarmKitAlarmService().schedule(_request());

      expect(outcome, AlarmOutcome.set);
      final call = calls.single;
      expect(call.method, 'schedule');
      expect(call.arguments, {
        'epochMs': DateTime(2026, 12, 21, 6, 30).millisecondsSinceEpoch,
        'title': 'Wake up',
        'openLabel': 'Rate your sleep',
        'payload': 'sleep_check_in:2026-12-21',
        'tintHex': '#112233',
      });
    });

    test('a failure on the native side is a refusal', () async {
      stub((_) async => throw PlatformException(code: 'SCHEDULE_ERROR'));
      expect(
        await AlarmKitAlarmService().schedule(_request()),
        AlarmOutcome.refused,
      );
    });

    test('only "authorized" is access', () async {
      final answers = ['authorized', 'denied', 'notDetermined'];
      stub((_) async => answers.removeAt(0));
      final service = AlarmKitAlarmService();
      expect(await service.requestAccess(), AlarmAccess.granted);
      expect(await service.requestAccess(), AlarmAccess.notGranted);
      expect(await service.access(), AlarmAccess.notGranted);
    });

    test(
      'hands back the payload of the alarm the app was opened from',
      () async {
        stub((_) async => 'sleep_check_in:2026-12-21');
        expect(
          await AlarmKitAlarmService().takeOpenedPayload(),
          'sleep_check_in:2026-12-21',
        );
      },
    );
  });

  group('PlatformAlarmService', () {
    PlatformAlarmService build({
      required bool iOS,
      required Future<Object?> Function(MethodCall) native,
      _FakePlugin? plugin,
    }) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('herculex/alarmkit'),
            native,
          );
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              const MethodChannel('herculex/alarmkit'),
              null,
            ),
      );
      final caps = _caps(iOS ? TargetPlatform.iOS : TargetPlatform.android);
      return PlatformAlarmService(
        alarmKit: AlarmKitAlarmService(),
        fallback: _service(plugin ?? _FakePlugin(), caps),
        canUseAlarmKit: iOS,
      );
    }

    test('iOS 26 rings through AlarmKit', () async {
      final plugin = _FakePlugin();
      final service = build(
        iOS: true,
        plugin: plugin,
        native: (call) async => call.method == 'schedule' ? true : true,
      );
      expect(await service.kind(), AlarmKind.alarm);
      expect(await service.schedule(_request()), AlarmOutcome.set);
      expect(plugin.scheduled, isEmpty);
    });

    test('iOS below 26 falls back to a reminder notification', () async {
      final plugin = _FakePlugin();
      final service = build(
        iOS: true,
        plugin: plugin,
        native: (call) async => call.method == 'isSupported' ? false : null,
      );
      expect(await service.kind(), AlarmKind.reminder);
      expect(await service.schedule(_request()), AlarmOutcome.set);
      expect(plugin.scheduled, hasLength(1));
    });

    test('a build without the native side falls back too', () async {
      final plugin = _FakePlugin();
      final service = build(
        iOS: true,
        plugin: plugin,
        native: (_) async => throw MissingPluginException(),
      );
      expect(await service.kind(), AlarmKind.reminder);
    });

    test('Android never asks AlarmKit', () async {
      final asked = <String>[];
      final service = build(
        iOS: false,
        native: (call) async {
          asked.add(call.method);
          return true;
        },
      );
      expect(await service.kind(), AlarmKind.alarm);
      await service.schedule(_request());
      expect(await service.takeOpenedPayload(), isNull);
      expect(asked.where((m) => m != 'cancel'), isEmpty);
    });

    test('cancel clears AlarmKit and the notification', () async {
      final plugin = _FakePlugin();
      final asked = <String>[];
      final service = build(
        iOS: true,
        plugin: plugin,
        native: (call) async {
          asked.add(call.method);
          return true;
        },
      );
      await service.cancel();
      expect(asked, ['cancel']);
      expect(plugin.cancelled, [NotificationAlarmService.notifId]);
    });
  });
}
