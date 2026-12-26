import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:herculex/core/utils/clock_text.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_insight_composer.dart';
import 'package:herculex/features/sleep/domain/intelligence/tonight_outlook.dart';
import 'package:herculex/features/sleep/domain/sleep_outlook_notification_payload.dart';
import 'package:timezone/timezone.dart' as tz;

/// Schedules the opt-in evening alert with tonight's sleep outlook, once, two
/// hours before the usual bedtime or the suggested one, whichever is earlier:
/// an alert that says "bed by 22:55" is no use at 22:30. Rescheduled whenever
/// the day's data may have changed; it never runs Dart work when it fires. When
/// tonight's time has passed the alert moves to tomorrow with the generic text,
/// so an app left closed for a day still gets one.
class SleepOutlookNotificationScheduler {
  static const channelId = 'sleep_outlook';
  static const notifId = 4101;

  static const _title = "Tonight's sleep outlook";
  static const _readyBody = 'Your sleep outlook for tonight is ready.';

  /// How long before bedtime the alert fires.
  static const _leadTime = Duration(hours: 2);

  /// When the usual bedtime is not known yet.
  static const _fallbackHour = 21;

  final FlutterLocalNotificationsPlugin _plugin;

  SleepOutlookNotificationScheduler(this._plugin);

  /// Clears the alert, then sets tonight's unless [enabled] is false; if
  /// tonight's time has already passed, tomorrow's goes in with the generic
  /// text. [usualBedtime] is the clock time of tonight's usual bedtime on the
  /// date it falls on (after midnight it is tomorrow's).
  Future<void> reschedule({
    required bool enabled,
    required TonightOutlook? outlook,
    required DateTime? usualBedtime,
    required DateTime now,
    bool use24h = true,
  }) async {
    await cancel();
    if (!enabled) return;

    final usualFire =
        usualBedtime?.subtract(_leadTime) ??
        DateTime(now.year, now.month, now.day, _fallbackHour);
    final suggestedFire = outlook?.suggestedBedtime?.subtract(_leadTime);
    final fire = suggestedFire != null && suggestedFire.isBefore(usualFire)
        ? suggestedFire
        : usualFire;
    // Wall-clock components on both sides, as the other schedulers do, so a
    // DST change cannot move the hour.
    var scheduled = tz.TZDateTime(
      tz.local,
      fire.year,
      fire.month,
      fire.day,
      fire.hour,
      fire.minute,
    );
    final today = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      now.hour,
      now.minute,
    );
    var generic = false;
    if (!scheduled.isAfter(today)) {
      // Tomorrow's outlook is not known yet: the usual time, the generic text.
      scheduled = tz.TZDateTime(
        tz.local,
        usualFire.year,
        usualFire.month,
        usualFire.day + 1,
        usualFire.hour,
        usualFire.minute,
      );
      generic = true;
    }

    const androidDetails = AndroidNotificationDetails(
      channelId,
      'Sleep Outlook',
      icon: '@drawable/ic_stat_herculex',
      channelDescription: "Tonight's sleep outlook, before bedtime",
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
    );
    const iOSDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: false,
      presentSound: true,
    );
    final body = generic ? _readyBody : _body(outlook, use24h);

    Future<void> schedule(AndroidScheduleMode mode) => _plugin.zonedSchedule(
      notifId,
      _title,
      body,
      scheduled,
      const NotificationDetails(android: androidDetails, iOS: iOSDetails),
      androidScheduleMode: mode,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      payload: sleepOutlookNotificationPayload,
    );

    try {
      await schedule(AndroidScheduleMode.exactAllowWhileIdle);
    } catch (_) {
      try {
        await schedule(AndroidScheduleMode.inexactAllowWhileIdle);
      } catch (e) {
        if (kDebugMode) {
          debugPrint('SleepOutlookNotificationScheduler: schedule failed ($e)');
        }
      }
    }
  }

  static String _body(TonightOutlook? outlook, bool use24h) {
    if (outlook == null) return _readyBody;
    if (outlook.expected.isNotEmpty) {
      return expectedPatternLine(outlook.expected.first);
    }
    final bedtime = outlook.suggestedBedtime;
    if (bedtime != null) {
      return 'Aim for bed by ${clockText(bedtime, use24h: use24h)}.';
    }
    return _readyBody;
  }

  Future<void> cancel() async {
    try {
      await _plugin.cancel(notifId);
    } catch (_) {}
  }
}
