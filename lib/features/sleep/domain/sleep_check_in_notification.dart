import 'package:herculex/features/sleep/domain/sleep_check_in.dart';

const _payloadPrefix = 'sleep_check_in:';
final _isoDate = RegExp(r'^\d{4}-\d{2}-\d{2}$');

/// Carried by the morning question; the date is the night it asks about.
String sleepCheckInPayload(String dateIso) => '$_payloadPrefix$dateIso';

/// The night a payload asks about, or null when it is not a check-in.
String? sleepCheckInDateFromPayload(String? payload) {
  if (payload == null || !payload.startsWith(_payloadPrefix)) return null;
  final dateIso = payload.substring(_payloadPrefix.length);
  return _isoDate.hasMatch(dateIso) ? dateIso : null;
}

/// The answers offered on the notification itself.
enum SleepCheckInAnswer {
  great('sleep_check_in_great', 'Great', SleepMood.great),
  okay('sleep_check_in_okay', 'Okay', SleepMood.okay),
  rough('sleep_check_in_rough', 'Rough', SleepMood.poor);

  const SleepCheckInAnswer(this.actionId, this.label, this.mood);

  final String actionId;
  final String label;
  final SleepMood mood;

  static SleepMood? moodFor(String? actionId) {
    for (final answer in SleepCheckInAnswer.values) {
      if (answer.actionId == actionId) return answer.mood;
    }
    return null;
  }
}

/// The time the question is asked until the user picks another.
const checkInDefaultTime = '09:00';

/// The latest it can be asked: noon.
const checkInLatestMinute = 12 * 60;

/// How many mornings are scheduled ahead, so the question keeps coming when the
/// app is not opened and a lock-screen answer needs nothing else.
const checkInDaysAhead = 7;

/// The chosen "HH:MM" as minutes since midnight, never later than noon. An
/// unreadable value reads as [checkInDefaultTime].
int checkInMinute(String hhmm) {
  final minute = _minuteOfDay(hhmm) ?? _minuteOfDay(checkInDefaultTime)!;
  return minute > checkInLatestMinute ? checkInLatestMinute : minute;
}

int? _minuteOfDay(String hhmm) {
  final parts = hhmm.split(':');
  if (parts.length != 2) return null;
  final hour = int.tryParse(parts[0]);
  final minute = int.tryParse(parts[1]);
  if (hour == null || hour < 0 || hour > 23) return null;
  if (minute == null || minute < 0 || minute > 59) return null;
  return hour * 60 + minute;
}
