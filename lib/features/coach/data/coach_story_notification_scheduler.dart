import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/features/coach/domain/coach_story_notification.dart';
import 'package:herculex/features/sleep/domain/intelligence/iso_day.dart';
import 'package:herculex/features/sleep/domain/sleep_check_in_notification.dart';
import 'package:timezone/timezone.dart' as tz;

/// Schedules "your day is ready" at the morning time for the next
/// [checkInDaysAhead] mornings, for the user who has switched the check-in
/// off. The text never names the day's subject: it is set days ahead, and the
/// story is worked out when it is opened.
class CoachStoryNotificationScheduler {
  static const channelId = 'coach_story';

  /// One id per morning, [firstNotifId] to `+ checkInDaysAhead - 1`.
  static const firstNotifId = 4130;

  static const title = "Today's story is ready";
  static const body = 'The one thing worth your attention today.';

  final FlutterLocalNotificationsPlugin _plugin;

  CoachStoryNotificationScheduler(this._plugin);

  /// Clears every morning when [enabled] is false, and otherwise (re)sets each
  /// coming one whose time has not passed.
  Future<void> reschedule({
    required bool enabled,
    required int minuteOfDay,
    required DateTime now,
  }) async {
    final today = tz.TZDateTime.from(now, tz.local);
    for (var i = 0; i < checkInDaysAhead; i++) {
      final day = now.addDays(i);
      final id = _idFor(day);
      if (!enabled) {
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
      await _schedule(id, due, formatIsoDay(day));
    }
  }

  static int _idFor(DateTime day) =>
      firstNotifId + DateTime(2026).calendarDaysUntil(day) % checkInDaysAhead;

  Future<void> _schedule(int id, tz.TZDateTime due, String dateIso) async {
    const android = AndroidNotificationDetails(
      channelId,
      'Morning story',
      icon: '@drawable/ic_stat_herculex',
      channelDescription: "Today's one thing",
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
    );
    const iOS = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: false,
      presentSound: true,
    );

    Future<void> schedule(AndroidScheduleMode mode) => _plugin.zonedSchedule(
      id,
      title,
      body,
      due,
      const NotificationDetails(android: android, iOS: iOS),
      androidScheduleMode: mode,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      payload: coachStoryPayload(dateIso),
    );

    try {
      await schedule(AndroidScheduleMode.exactAllowWhileIdle);
    } catch (_) {
      try {
        await schedule(AndroidScheduleMode.inexactAllowWhileIdle);
      } catch (e) {
        if (kDebugMode) {
          debugPrint('CoachStoryNotificationScheduler: schedule failed ($e)');
        }
      }
    }
  }

  Future<void> _cancel(int id) async {
    try {
      await _plugin.cancel(id);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('CoachStoryNotificationScheduler: cancel failed ($e)');
      }
    }
  }
}
