import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/features/sleep/data/sleep_check_in_repository.dart';
import 'package:herculex/features/sleep/domain/sleep_check_in.dart';
import 'package:herculex/features/sleep/domain/sleep_check_in_notification.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Where a check-in notification goes while the app is running. The app sets
/// both callbacks.
class SleepCheckInTaps {
  static Future<void> Function(String dateIso)? onOpen;
  static Future<void> Function(String dateIso, SleepMood mood)? onAnswer;

  /// True when [details] was a check-in, whether or not a callback is set.
  static Future<bool> dispatch(NotificationResponse details) async {
    final dateIso = sleepCheckInDateFromPayload(details.payload);
    if (dateIso == null) return false;
    final mood = SleepCheckInAnswer.moodFor(details.actionId);
    if (mood == null) {
      await onOpen?.call(dateIso);
    } else {
      await onAnswer?.call(dateIso, mood);
    }
    return true;
  }
}

/// Saves an answer tapped on the notification itself. Runs in the notification
/// isolate, with no app around it: the running app reads it on its next resume.
/// True when [details] was a check-in.
Future<bool> handleSleepCheckInBackgroundTap(
  NotificationResponse details,
  SharedPreferences prefs, {
  Clock clock = const SystemClock(),
}) async {
  final dateIso = sleepCheckInDateFromPayload(details.payload);
  if (dateIso == null) return false;
  final mood = SleepCheckInAnswer.moodFor(details.actionId);
  if (mood == null) return true;
  final repo = SleepCheckInRepository(prefs);
  await repo.saveMood(dateIso, mood, clock.now());
  repo.dispose();
  return true;
}
