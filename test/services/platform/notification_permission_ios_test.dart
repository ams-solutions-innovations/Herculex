import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/services/platform/workout_notification_service.dart';
import 'package:timezone/data/latest.dart' as tzdata;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('an iPhone is asked for alerts at the first rest alert', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    tzdata.initializeTimeZones();
    IOSFlutterLocalNotificationsPlugin.registerWith();
    final calls = <MethodCall>[];
    const channel = MethodChannel('dexterous.com/flutter/local_notifications');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final service = WorkoutNotificationService.instance;

    await service.init();
    expect(calls.map((c) => c.method), ['initialize']);

    await service.scheduleRestTimer(90, 'Bench Press');

    final request = calls.singleWhere((c) => c.method == 'requestPermissions');
    expect(request.arguments, containsPair('alert', true));
    expect(request.arguments, containsPair('sound', true));
  });
}
