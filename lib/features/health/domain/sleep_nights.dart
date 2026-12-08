import 'package:herculex/core/utils/calendar_dates.dart';

/// Sleep that ends at or after this hour counts for the next day: an evening
/// nap belongs to the night ahead, a 15:00 nap to the day it happened in.
const sleepDayCutoffHour = 18;

/// Total hours slept per day (`yyyy-MM-dd`, local), from raw sleep intervals.
///
/// Overlapping or touching intervals (a phone and a watch recording the same
/// night, or consecutive stages) are merged first, so nothing counts twice.
/// Each merged block belongs to the day its sleeper woke up on, moved to the
/// next day when it ends at or after [sleepDayCutoffHour].
Map<String, double> sleepHoursByNight(
  Iterable<(DateTime, DateTime)> intervals,
) {
  final sorted = [
    for (final interval in intervals)
      if (interval.$2.isAfter(interval.$1)) interval,
  ]..sort((a, b) => a.$1.compareTo(b.$1));

  final hoursByDay = <String, double>{};
  void addBlock(DateTime start, DateTime end) {
    final key = sleepDayOf(end);
    hoursByDay[key] =
        (hoursByDay[key] ?? 0) + end.difference(start).inMinutes / 60.0;
  }

  DateTime? blockStart;
  DateTime? blockEnd;
  for (final (start, end) in sorted) {
    if (blockStart == null || blockEnd == null) {
      blockStart = start;
      blockEnd = end;
    } else if (!start.isAfter(blockEnd)) {
      if (end.isAfter(blockEnd)) blockEnd = end;
    } else {
      addBlock(blockStart, blockEnd);
      blockStart = start;
      blockEnd = end;
    }
  }
  if (blockStart != null && blockEnd != null) addBlock(blockStart, blockEnd);
  return hoursByDay;
}

/// The day (`yyyy-MM-dd`) that sleep ending at [end] belongs to.
String sleepDayOf(DateTime end) {
  final d = end.hour >= sleepDayCutoffHour ? end.addDays(1) : end;
  return '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}
