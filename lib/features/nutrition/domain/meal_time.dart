import 'package:herculex/core/utils/calendar_dates.dart';

/// A time before this hour, picked on a diary day, belongs to the small hours
/// of the next calendar day: a snack after midnight, logged on the evening's
/// diary (heuristic; spec §8).
const int kLateNightRolloverHour = 4;

/// When a meal logged on [diaryDate] was eaten, from the hour and minute the
/// user picked. A time before [kLateNightRolloverHour] lands on the next
/// calendar day, so 00:30 on the diary for 8 December is 9 December 00:30 and
/// sits before that night's bedtime, not 24 hours earlier.
DateTime eatenAtFor({
  required DateTime diaryDate,
  required int hour,
  required int minute,
}) {
  final day = diaryDate.dateOnly;
  final onDay = hour < kLateNightRolloverHour ? day.addDays(1) : day;
  return DateTime(onDay.year, onDay.month, onDay.day, hour, minute);
}
