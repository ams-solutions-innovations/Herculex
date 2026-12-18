import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/features/coach/data/coach_story_notification_scheduler.dart';
import 'package:herculex/features/coach/domain/coach_story_notification.dart';
import 'package:herculex/features/notifications/application/notification_settings_provider.dart';
import 'package:herculex/features/nutrition/domain/meal.dart' show dateIso;
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/sleep/data/sleep_check_in_notification_scheduler.dart';
import 'package:herculex/features/sleep/domain/sleep_check_in_notification.dart';

final sleepCheckInNotificationSchedulerProvider =
    Provider<SleepCheckInNotificationScheduler>((ref) {
      return SleepCheckInNotificationScheduler(
        ref.watch(localNotificationsPluginProvider),
      );
    });

final coachStoryNotificationSchedulerProvider =
    Provider<CoachStoryNotificationScheduler>((ref) {
      return CoachStoryNotificationScheduler(
        ref.watch(localNotificationsPluginProvider),
      );
    });

/// Sets or clears the morning question from what the app knows now. Called
/// after a health sync, when the setting or a rating changes and when the app
/// comes back to the foreground; a failure leaves the alerts as they were.
///
/// Calls run one after another, so one that started before a rating was saved
/// cannot put that morning's question back.
final sleepCheckInRescheduleProvider = Provider<Future<void> Function()>((ref) {
  var queue = Future<void>.value();

  Future<void> run() async {
    try {
      final now = ref.read(clockProvider).now();
      final night = await ref
          .read(sleepRepositoryProvider)
          .getSleepForDate(dateIso(now));
      final settings = ref.read(notificationSettingsProvider);
      final ping = morningPingFor(
        checkInEnabled: settings.sleepCheckInEnabled,
        storyEnabled: settings.coachStoryEnabled,
      );
      final minute = checkInMinute(settings.sleepCheckInTimeHHMM);
      await ref
          .read(coachStoryNotificationSchedulerProvider)
          .reschedule(
            enabled: ping == MorningPing.story,
            minuteOfDay: minute,
            now: now,
          );
      await ref
          .read(sleepCheckInNotificationSchedulerProvider)
          .reschedule(
            enabled: ping == MorningPing.checkIn,
            minuteOfDay: minute,
            isSettled: ref.read(sleepCheckInRepositoryProvider).isSettled,
            now: now,
            // A night typed in by hand is not something the watch said.
            lastNightHours: night == null || night.isManual
                ? null
                : night.totalHours,
          );
    } catch (e) {
      if (kDebugMode) debugPrint('Sleep check-in reschedule skipped: $e');
    }
  }

  return () => queue = queue.then((_) => run());
});
