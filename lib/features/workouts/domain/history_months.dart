/// One calendar month of the workout history list.
class HistoryMonth<T> {
  const HistoryMonth({
    required this.month,
    required this.items,
    required this.totalTime,
  });

  /// The first day of the month, local time.
  final DateTime month;
  final List<T> items;

  /// Time actually trained: the sum of every item's start-to-end length.
  final Duration totalTime;

  int get count => items.length;
}

/// Splits [items] (newest first) into calendar months, keeping their order.
/// [startOf] says when an item began; [lengthOf] how long it lasted, or null
/// when that is unknown (it then adds nothing to the month's time).
///
/// Months are read off the local calendar date, never by adding 24 h, so a
/// workout near midnight or a DST change cannot land in the wrong month.
List<HistoryMonth<T>> groupByMonth<T>(
  List<T> items, {
  required DateTime Function(T) startOf,
  required Duration? Function(T) lengthOf,
}) {
  final months = <HistoryMonth<T>>[];
  for (final item in items) {
    final start = startOf(item);
    final month = DateTime(start.year, start.month);
    final length = lengthOf(item) ?? Duration.zero;
    if (months.isNotEmpty && months.last.month == month) {
      final last = months.removeLast();
      months.add(
        HistoryMonth(
          month: month,
          items: [...last.items, item],
          totalTime: last.totalTime + length,
        ),
      );
    } else {
      months.add(HistoryMonth(month: month, items: [item], totalTime: length));
    }
  }
  return months;
}

/// "45 min", "4 h" or "4 h 12 min".
String formatTrainedTime(Duration d) {
  final hours = d.inHours;
  final minutes = d.inMinutes % 60;
  if (hours == 0) return '$minutes min';
  return minutes == 0 ? '$hours h' : '$hours h $minutes min';
}
