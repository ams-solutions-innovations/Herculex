import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:herculex/features/sleep/domain/sleep_outlook_notification_payload.dart';
import 'package:timezone/timezone.dart' as tz;

/// The one-off "bed soon" reminder the user sets from Insights. It never
/// repeats: asking again tomorrow is a new decision.
class BedtimeReminderScheduler {
  static const channelId = 'bedtime_reminder';
  static const notifId = 4102;
  static const _title = 'Time to wind down';

  final FlutterLocalNotificationsPlugin _plugin;

  BedtimeReminderScheduler(this._plugin);

  /// Sets tonight's reminder for [at], replacing any earlier one. False when
  /// the phone would not take it, so the screen can say so.
  Future<bool> schedule({required DateTime at, required String body}) async {
    await cancel();
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        channelId,
        'Bedtime reminder',
        icon: '@drawable/ic_stat_herculex',
        channelDescription: 'The bedtime reminder you set for tonight',
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: false,
        presentSound: true,
      ),
    );
    // Wall-clock components, so a DST change cannot move the hour.
    final when = tz.TZDateTime(
      tz.local,
      at.year,
      at.month,
      at.day,
      at.hour,
      at.minute,
    );
    for (final mode in const [
      AndroidScheduleMode.exactAllowWhileIdle,
      // Exact alarms can be refused; a few minutes late beats none.
      AndroidScheduleMode.inexactAllowWhileIdle,
    ]) {
      try {
        await _plugin.zonedSchedule(
          notifId,
          _title,
          body,
          when,
          details,
          androidScheduleMode: mode,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          // It only opens the Sleep page, as the outlook's tap does.
          payload: sleepOutlookNotificationPayload,
        );
        return true;
      } on Exception catch (e) {
        debugPrint('BedtimeReminderScheduler: $mode failed ($e)');
      }
    }
    return false;
  }

  Future<bool> isScheduled() async {
    try {
      final pending = await _plugin.pendingNotificationRequests();
      return pending.any((p) => p.id == notifId);
    } on Exception catch (e) {
      debugPrint('BedtimeReminderScheduler: pending lookup failed ($e)');
      return false;
    }
  }

  Future<void> cancel() async {
    try {
      await _plugin.cancel(notifId);
    } on Exception catch (e) {
      debugPrint('BedtimeReminderScheduler: cancel failed ($e)');
    }
  }
}
