import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/services/platform/workout_notification_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the live workout alert never banners over the open app', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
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

    await service.showOrUpdate(
      sessionId: 1,
      startedAt: DateTime(2026, 12, 14, 9),
      exerciseName: 'Bench Press',
    );
    await service.cancel();

    final post = calls.singleWhere((c) => c.method == 'show');
    final ios = (post.arguments as Map)['platformSpecifics'] as Map;
    // iOS 14+ reads these two, not presentAlert, and both default to on.
    expect(ios['presentBanner'], isFalse);
    expect(ios['presentList'], isFalse);
  });
}
