import 'dart:async';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/features/notifications/data/daily_log_notification_scheduler.dart';
import 'package:herculex/features/notifications/data/meal_notification_scheduler.dart';
import 'package:herculex/features/notifications/data/notification_settings_repository.dart';
import 'package:herculex/features/notifications/data/weekly_report_notification_scheduler.dart';
import 'package:herculex/features/notifications/domain/notification_settings.dart';
import 'package:herculex/features/sleep/data/sleep_outlook_notification_scheduler.dart';
import 'package:herculex/features/sleep/domain/sleep_check_in_notification.dart';
import 'package:herculex/features/supplements/data/supplement_notification_scheduler.dart';
import 'package:herculex/services/platform/workout_notification_service.dart';

final notificationSettingsRepositoryProvider =
    Provider<NotificationSettingsRepository>((ref) {
      final repo = NotificationSettingsRepository(
        ref.watch(sharedPreferencesProvider),
      );
      ref.onDispose(repo.dispose);
      return repo;
    });

class NotificationSettingsNotifier extends StateNotifier<NotificationSettings> {
  final NotificationSettingsRepository _repo;

  NotificationSettingsNotifier(
    this._repo, {
    Future<void> Function()? requestPermission,
  }) : _requestPermission = requestPermission,
       super(_repo.load());

  /// Asks the system for notification permission when a reminder is switched
  /// on: the in-context fallback for "Not now" in onboarding.
  final Future<void> Function()? _requestPermission;

  Future<void> update(NotificationSettings settings) async {
    final switchedOn = _switchedSomethingOn(state, settings);
    state = settings;
    await _repo.save(settings);
    // Not awaited: the switch is saved whatever the system prompt answers.
    if (switchedOn) unawaited(_requestPermission?.call());
  }

  static bool _switchedSomethingOn(
    NotificationSettings before,
    NotificationSettings after,
  ) {
    List<bool> switches(NotificationSettings s) => [
      s.mealRemindersEnabled,
      s.fastingGoalReachedEnabled,
      s.fastingScheduleRemindersEnabled,
      s.supplementRemindersEnabled,
      s.postWorkoutSupplementEnabled,
      s.activeWorkoutBannerEnabled,
      s.restTimerAlertsEnabled,
      s.dailyLogReminderEnabled,
      s.weeklyReportEnabled,
      s.sleepOutlookEnabled,
      s.sleepCheckInEnabled,
      s.coachStoryEnabled,
    ];
    final old = switches(before);
    final now = switches(after);
    return [
      for (var i = 0; i < now.length; i++) now[i] && !old[i],
    ].contains(true);
  }

  Future<void> setMealRemindersEnabled(bool enabled) async {
    await update(state.copyWith(mealRemindersEnabled: enabled));
  }

  Future<void> setMealSlotEnabled(String slotKey, bool enabled) async {
    final map = {...state.mealEnabled, slotKey: enabled};
    await update(state.copyWith(mealEnabled: map));
  }

  Future<void> setMealTime(String slotKey, String timeHHMM) async {
    final map = {...state.mealTimes, slotKey: timeHHMM};
    await update(state.copyWith(mealTimes: map));
  }

  Future<void> setFastingGoalReachedEnabled(bool enabled) async {
    await update(state.copyWith(fastingGoalReachedEnabled: enabled));
  }

  Future<void> setFastingScheduleRemindersEnabled(bool enabled) async {
    await update(state.copyWith(fastingScheduleRemindersEnabled: enabled));
  }

  Future<void> setSupplementRemindersEnabled(bool enabled) async {
    await update(state.copyWith(supplementRemindersEnabled: enabled));
  }

  Future<void> setPostWorkoutSupplementEnabled(bool enabled) async {
    await update(state.copyWith(postWorkoutSupplementEnabled: enabled));
  }

  Future<void> setActiveWorkoutBannerEnabled(bool enabled) async {
    await update(state.copyWith(activeWorkoutBannerEnabled: enabled));
  }

  Future<void> setRestTimerAlertsEnabled(bool enabled) async {
    await update(state.copyWith(restTimerAlertsEnabled: enabled));
  }

  Future<void> setDailyLogReminderEnabled(bool enabled) async {
    await update(state.copyWith(dailyLogReminderEnabled: enabled));
  }

  Future<void> setDailyLogTime(String timeHHMM) async {
    await update(state.copyWith(dailyLogTimeHHMM: timeHHMM));
  }

  Future<void> setWeeklyReportEnabled(bool enabled) async {
    await update(state.copyWith(weeklyReportEnabled: enabled));
  }

  Future<void> setWeeklyReportTime(String timeHHMM) async {
    await update(state.copyWith(weeklyReportTimeHHMM: timeHHMM));
  }

  Future<void> setSleepOutlookEnabled(bool enabled) async {
    await update(state.copyWith(sleepOutlookEnabled: enabled));
  }

  Future<void> setSleepCheckInEnabled(bool enabled) async {
    await update(state.copyWith(sleepCheckInEnabled: enabled));
  }

  Future<void> setCoachStoryEnabled(bool enabled) async {
    await update(state.copyWith(coachStoryEnabled: enabled));
  }

  /// Stored as picked, but never later than noon.
  Future<void> setSleepCheckInTime(String timeHHMM) async {
    final minute = checkInMinute(timeHHMM);
    final h = (minute ~/ 60).toString().padLeft(2, '0');
    final m = (minute % 60).toString().padLeft(2, '0');
    await update(state.copyWith(sleepCheckInTimeHHMM: '$h:$m'));
  }
}

final notificationSettingsProvider =
    StateNotifierProvider<NotificationSettingsNotifier, NotificationSettings>((
      ref,
    ) {
      return NotificationSettingsNotifier(
        ref.watch(notificationSettingsRepositoryProvider),
        requestPermission: ref.watch(platformCapabilitiesProvider).isWeb
            ? null
            : WorkoutNotificationService.instance.ensurePermission,
      );
    });

final localNotificationsPluginProvider =
    Provider<FlutterLocalNotificationsPlugin>((ref) {
      return FlutterLocalNotificationsPlugin();
    });

final mealNotificationSchedulerProvider = Provider<MealNotificationScheduler>((
  ref,
) {
  return MealNotificationScheduler(ref.watch(localNotificationsPluginProvider));
});

final dailyLogNotificationSchedulerProvider =
    Provider<DailyLogNotificationScheduler>((ref) {
      return DailyLogNotificationScheduler(
        ref.watch(localNotificationsPluginProvider),
      );
    });

final weeklyReportNotificationSchedulerProvider =
    Provider<WeeklyReportNotificationScheduler>((ref) {
      return WeeklyReportNotificationScheduler(
        ref.watch(localNotificationsPluginProvider),
        clock: ref.watch(clockProvider),
      );
    });

final supplementNotificationSchedulerProvider =
    Provider<SupplementNotificationScheduler>((ref) {
      return SupplementNotificationScheduler(
        ref.watch(localNotificationsPluginProvider),
        clock: ref.watch(clockProvider),
      );
    });

final sleepOutlookNotificationSchedulerProvider =
    Provider<SleepOutlookNotificationScheduler>((ref) {
      return SleepOutlookNotificationScheduler(
        ref.watch(localNotificationsPluginProvider),
      );
    });
