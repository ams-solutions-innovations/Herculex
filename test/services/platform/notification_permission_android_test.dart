import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/services/platform/workout_notification_service.dart';
import 'package:timezone/data/latest.dart' as tzdata;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'Android is not asked at app start, only at the first rest alert, once',
    () async {
      tzdata.initializeTimeZones();
      AndroidFlutterLocalNotificationsPlugin.registerWith();
      final calls = <String>[];
      const channel = MethodChannel(
        'dexterous.com/flutter/local_notifications',
      );
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final service = WorkoutNotificationService.instance;

      await service.init();
      expect(calls, ['initialize']);

      await service.scheduleRestTimer(90, 'Bench Press');
      await service.scheduleRestTimer(90, 'Bench Press');

      expect(calls.where((c) => c == 'requestNotificationsPermission'), [
        'requestNotificationsPermission',
      ]);
      expect(
        calls.indexOf('requestNotificationsPermission'),
        lessThan(calls.indexOf('zonedSchedule')),
      );
    },
  );
}
