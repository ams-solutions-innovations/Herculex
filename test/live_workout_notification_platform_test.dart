import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/services/platform/workout_notification_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('dexterous.com/flutter/local_notifications');
  late List<String> calls;

  setUp(() {
    calls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          return true;
        });
  });

  tearDown(() async {
    await WorkoutNotificationService.instance.cancel();
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Future<void> showSet(double kg) =>
      WorkoutNotificationService.instance.showOrUpdate(
        sessionId: 1,
        startedAt: DateTime(2026, 12, 29, 10),
        exerciseName: 'Barbell Bench Press',
        weightLabel: '$kg kg',
        reps: 8,
      );

  // An iPhone has no ongoing notification: every re-post is a new banner,
  // copied to the watch, so changing the weight kept interrupting.
  test('an iPhone posts no live-workout notification', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    IOSFlutterLocalNotificationsPlugin.registerWith();

    await showSet(60);
    await showSet(62.5);

    expect(calls, isNot(contains('show')));
  });

  test('Android keeps its ongoing notification', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    AndroidFlutterLocalNotificationsPlugin.registerWith();

    await showSet(60);

    expect(calls, contains('show'));
  });
}
