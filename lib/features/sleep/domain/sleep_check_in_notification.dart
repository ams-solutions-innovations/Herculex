import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/features/sleep/domain/intelligence/iso_day.dart';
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

/// How long after the usual wake time the question arrives.
const checkInAfterWakeMinutes = 20;

/// When the usual wake time is not known yet: 08:00.
const checkInFallbackMinute = 8 * 60;

/// How many mornings are scheduled ahead, so the question keeps coming when the
/// app is not opened and a lock-screen answer needs nothing else.
const checkInDaysAhead = 7;

/// When the next questions are due, from today: mornings that have passed or
/// are [isSettled] (rated or skipped) are left out.
List<DateTime> sleepCheckInTimes({
  required DateTime now,
  required int? usualWakeMinute,
  required bool Function(String dateIso) isSettled,
}) {
  final minute = usualWakeMinute == null
      ? checkInFallbackMinute
      : (usualWakeMinute + checkInAfterWakeMinutes) % (24 * 60);
  return [
    for (var i = 0; i < checkInDaysAhead; i++)
      if (now.addDays(i) case final day)
        if (DateTime(day.year, day.month, day.day, 0, minute) case final due
            when due.isAfter(now) && !isSettled(formatIsoDay(due)))
          due,
  ];
}
