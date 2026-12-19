import 'package:herculex/services/platform/alarm_kit_alarm_service.dart';
import 'package:herculex/services/platform/alarm_service.dart';

/// Picks the best way to wake the person on this phone: AlarmKit when the
/// phone is on iOS 26 or later and the native side answers, a notification
/// otherwise. The choice is made at the moment of use, so an update to iOS 26
/// is picked up without a restart.
class PlatformAlarmService implements AlarmService {
  PlatformAlarmService({
    required this.alarmKit,
    required this.fallback,
    required this.canUseAlarmKit,
  });

  /// iOS only; false on Android, where a notification is the alarm.
  final bool canUseAlarmKit;
  final AlarmKitAlarmService alarmKit;
  final AlarmService fallback;

  Future<AlarmService> _active() async =>
      canUseAlarmKit && await alarmKit.isSupported() ? alarmKit : fallback;

  @override
  Future<AlarmKind> kind() async => (await _active()).kind();

  @override
  Future<AlarmAccess> access() async => (await _active()).access();

  @override
  Future<AlarmAccess> requestAccess() async =>
      (await _active()).requestAccess();

  @override
  Future<AlarmOutcome> schedule(AlarmRequest request) async =>
      (await _active()).schedule(request);

  /// Clears both, so an alarm set before an iOS update is not left behind.
  @override
  Future<void> cancel() async {
    await alarmKit.cancel();
    await fallback.cancel();
  }

  @override
  Future<String?> takeOpenedPayload() async =>
      canUseAlarmKit ? alarmKit.takeOpenedPayload() : null;
}
