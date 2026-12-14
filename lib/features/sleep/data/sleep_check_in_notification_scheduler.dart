import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/features/sleep/domain/intelligence/iso_day.dart';
import 'package:herculex/features/sleep/domain/sleep_check_in_notification.dart';
import 'package:herculex/features/sleep/domain/sleep_duration_format.dart';
import 'package:timezone/timezone.dart' as tz;

/// Schedules "How did you sleep?" at the chosen time for the next
/// [checkInDaysAhead] mornings. It never runs Dart work when it fires, and the
/// app cannot tell in the background that the user has woken: nothing wires
/// HealthKit background delivery, so the time is the user's own.
class SleepCheckInNotificationScheduler {
  static const channelId = 'sleep_check_in';

  /// One id per morning, [firstNotifId] to `+ checkInDaysAhead - 1`.
  static const firstNotifId = 4110;

  static const _title = 'Good morning. How did you sleep?';
  static const _body = 'Rate it in 5 seconds.';

  /// The iPhone buttons, registered when the plugin starts. None asks for the
  /// foreground, so an answer saves without opening the app.
  static DarwinNotificationCategory get darwinCategory =>
      DarwinNotificationCategory(
        'sleep_check_in',
        actions: [
          for (final answer in SleepCheckInAnswer.values)
            DarwinNotificationAction.plain(answer.actionId, answer.label),
        ],
      );

  final FlutterLocalNotificationsPlugin _plugin;

  SleepCheckInNotificationScheduler(this._plugin);

  /// A rated or skipped morning is cleared, a coming one is (re)set, and one
  /// whose time has passed unanswered is left on screen. [lastNightHours] goes
  /// into today's text when the watch has already synced.
  Future<void> reschedule({
    required bool enabled,
    required int minuteOfDay,
    required bool Function(String dateIso) isSettled,
    required DateTime now,
    double? lastNightHours,
  }) async {
    final today = tz.TZDateTime.from(now, tz.local);
    for (var i = 0; i < checkInDaysAhead; i++) {
      final day = now.addDays(i);
      final id = _idFor(day);
      final dateIso = formatIsoDay(day);
      if (!enabled || isSettled(dateIso)) {
        await _cancel(id);
        continue;
      }
      // Wall-clock components, so a DST change cannot move the hour.
      final due = tz.TZDateTime(
        tz.local,
        day.year,
        day.month,
        day.day,
        0,
        minuteOfDay,
      );
      if (!due.isAfter(today)) continue;
      await _schedule(
        id,
        due,
        dateIso,
        i == 0 && lastNightHours != null
            ? 'Your watch says ${formatSleepDuration(lastNightHours)}. $_body'
            : _body,
      );
    }
  }

  /// The same id for a date whenever it is scheduled, so answering a morning
  /// clears the notification that asked about it.
  static int _idFor(DateTime day) =>
      firstNotifId + DateTime(2026).calendarDaysUntil(day) % checkInDaysAhead;

  Future<void> _schedule(
    int id,
    tz.TZDateTime due,
    String dateIso,
    String body,
  ) async {
    final android = AndroidNotificationDetails(
      channelId,
      'Morning check-in',
      icon: '@drawable/ic_stat_herculex',
      channelDescription: 'How did you sleep?',
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
      actions: [
        for (final answer in SleepCheckInAnswer.values)
          AndroidNotificationAction(
            answer.actionId,
            answer.label,
            cancelNotification: true,
          ),
      ],
    );
    final iOS = DarwinNotificationDetails(
      categoryIdentifier: darwinCategory.identifier,
      presentAlert: true,
      presentBadge: false,
      presentSound: true,
    );

    Future<void> schedule(AndroidScheduleMode mode) => _plugin.zonedSchedule(
      id,
      _title,
      body,
      due,
      NotificationDetails(android: android, iOS: iOS),
      androidScheduleMode: mode,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      payload: sleepCheckInPayload(dateIso),
    );

    try {
      await schedule(AndroidScheduleMode.exactAllowWhileIdle);
    } catch (_) {
      try {
        await schedule(AndroidScheduleMode.inexactAllowWhileIdle);
      } catch (e) {
        if (kDebugMode) {
          debugPrint('SleepCheckInNotificationScheduler: schedule failed ($e)');
        }
      }
    }
  }

  Future<void> _cancel(int id) async {
    try {
      await _plugin.cancel(id);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('SleepCheckInNotificationScheduler: cancel failed ($e)');
      }
    }
  }
}
