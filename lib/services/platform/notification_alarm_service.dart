import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/services/platform/alarm_service.dart';
import 'package:herculex/services/platform/app_permissions.dart';
import 'package:timezone/timezone.dart' as tz;

/// The wake-up through a local notification.
///
/// **Android:** an alarm-clock alarm (`AlarmManager.setAlarmClock`), with the
/// alarm sound on the alarm audio stream and repeating until it is dismissed.
/// That stream is not the ringer, so it sounds with the phone on silent.
/// If the phone refuses exact alarms, it is set approximately instead.
///
/// **iOS:** an ordinary notification, used below iOS 26. It does not ring
/// through silent mode, so it is a [AlarmKind.reminder].
class NotificationAlarmService implements AlarmService {
  NotificationAlarmService({
    required FlutterLocalNotificationsPlugin plugin,
    required PlatformCapabilities capabilities,
    required AppPermissions permissions,
  }) : _plugin = plugin,
       _capabilities = capabilities,
       _permissions = permissions;

  static const notifId = 4120;
  static const channelId = 'wake_alarm';

  /// The phone's own alarm sound.
  static const _alarmSoundUri = 'content://settings/system/alarm_alert';

  /// `Notification.FLAG_INSISTENT`: repeat the sound until it is dismissed.
  static const _flagInsistent = 4;

  /// An alarm nobody answered stops itself after this long.
  static const _giveUpAfter = Duration(minutes: 10);

  final FlutterLocalNotificationsPlugin _plugin;
  final PlatformCapabilities _capabilities;
  final AppPermissions _permissions;

  @override
  Future<AlarmKind> kind() async {
    if (_capabilities.isAndroid) return AlarmKind.alarm;
    if (_capabilities.isIOS) return AlarmKind.reminder;
    return AlarmKind.none;
  }

  @override
  Future<AlarmAccess> access() async =>
      await _permissions.isGranted(AppPermission.notifications)
      ? AlarmAccess.granted
      : AlarmAccess.notGranted;

  @override
  Future<AlarmAccess> requestAccess() async =>
      await _permissions.request(AppPermission.notifications)
      ? AlarmAccess.granted
      : AlarmAccess.notGranted;

  @override
  Future<AlarmOutcome> schedule(AlarmRequest request) async {
    if (await kind() == AlarmKind.none) return AlarmOutcome.refused;
    await cancel();
    // An instant, not wall-clock fields: the alarm is a number of minutes
    // after falling asleep, so a daylight-saving change must not move it.
    final when = tz.TZDateTime.from(request.at, tz.local);
    final details = _details(request);
    final modes = _capabilities.isAndroid
        ? const [
            AndroidScheduleMode.alarmClock,
            // Exact alarms can be refused; a few minutes late beats none.
            AndroidScheduleMode.inexactAllowWhileIdle,
          ]
        : const [AndroidScheduleMode.exactAllowWhileIdle];
    for (final mode in modes) {
      try {
        await _plugin.zonedSchedule(
          notifId,
          request.title,
          request.body,
          when,
          details,
          androidScheduleMode: mode,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          payload: request.payload,
        );
        return mode == AndroidScheduleMode.inexactAllowWhileIdle
            ? AlarmOutcome.setApproximately
            : AlarmOutcome.set;
      } on PlatformException catch (e) {
        debugPrint('NotificationAlarmService: $mode failed (${e.code})');
      }
    }
    return AlarmOutcome.refused;
  }

  @override
  Future<void> cancel() async {
    try {
      await _plugin.cancel(notifId);
    } on PlatformException catch (e) {
      debugPrint('NotificationAlarmService: cancel failed (${e.code})');
    }
  }

  /// The notification itself carries the check-in payload: a tap opens it.
  @override
  Future<String?> takeOpenedPayload() async => null;

  NotificationDetails _details(AlarmRequest request) => NotificationDetails(
    android: AndroidNotificationDetails(
      channelId,
      'Wake-up alarm',
      icon: '@drawable/ic_stat_herculex',
      channelDescription: 'The alarm you set for tomorrow morning',
      importance: Importance.max,
      priority: Priority.max,
      category: AndroidNotificationCategory.alarm,
      audioAttributesUsage: AudioAttributesUsage.alarm,
      sound: const UriAndroidNotificationSound(_alarmSoundUri),
      additionalFlags: Int32List.fromList(const [_flagInsistent]),
      timeoutAfter: _giveUpAfter.inMilliseconds,
      visibility: NotificationVisibility.public,
    ),
    iOS: const DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: false,
      presentSound: true,
    ),
  );
}
