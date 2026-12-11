import 'package:herculex/core/utils/calendar_dates.dart';

/// A time before this hour, picked on a diary day, belongs to the small hours
/// of the next calendar day: a snack after midnight, logged on the evening's
/// diary (heuristic; spec §8).
const int kLateNightRolloverHour = 4;

/// When a meal logged on [diaryDate] was eaten, from the hour and minute the
/// user picked. A time before [kLateNightRolloverHour] lands on the next
/// calendar day, so 00:30 on the diary for 8 December is 9 December 00:30 and
/// sits before that night's bedtime, not 24 hours earlier.
///
/// With [now], a rolled-forward time that would lie in the future is not used
/// when the same time on the diary day has already passed: at 02:00 on 8
/// December, 01:15 on the diary for 8 December means 8 December 01:15, not 9
/// December 01:15, and a time never lands a day ahead of the clock.
DateTime eatenAtFor({
  required DateTime diaryDate,
  required int hour,
  required int minute,
  DateTime? now,
}) {
  final day = diaryDate.dateOnly;
  final sameDay = DateTime(day.year, day.month, day.day, hour, minute);
  if (hour >= kLateNightRolloverHour) return sameDay;
  final next = day.addDays(1);
  final rolled = DateTime(next.year, next.month, next.day, hour, minute);
  if (now != null && rolled.isAfter(now) && !sameDay.isAfter(now)) {
    return sameDay;
  }
  return rolled;
}
