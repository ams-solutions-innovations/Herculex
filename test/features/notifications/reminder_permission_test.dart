import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/notifications/application/notification_settings_provider.dart';
import 'package:herculex/features/notifications/data/notification_settings_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test(
    'switching a reminder on asks for permission, anything else does not',
    () async {
      SharedPreferences.setMockInitialValues({});
      final repo = NotificationSettingsRepository(
        await SharedPreferences.getInstance(),
      );
      addTearDown(repo.dispose);
      var asked = 0;
      final notifier = NotificationSettingsNotifier(
        repo,
        requestPermission: () async => asked++,
      );
      addTearDown(notifier.dispose);

      await notifier.setDailyLogReminderEnabled(true);
      expect(asked, 1);

      await notifier.setDailyLogTime('07:30');
      await notifier.setDailyLogReminderEnabled(true); // already on
      await notifier.setDailyLogReminderEnabled(false);
      expect(asked, 1);

      await notifier.setWeeklyReportEnabled(false);
      await notifier.setWeeklyReportEnabled(true);
      expect(asked, 2);
    },
  );
}
