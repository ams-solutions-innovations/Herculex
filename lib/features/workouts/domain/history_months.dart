import 'package:intl/intl.dart';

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

/// One Monday–Sunday week inside a month of the workout history list.
class HistoryWeek<T> {
  const HistoryWeek({
    required this.weekStart,
    required this.items,
    required this.totalTime,
  });

  /// The Monday that starts this week, local date at 00:00.
  final DateTime weekStart;
  final List<T> items;
  final Duration totalTime;

  int get count => items.length;

  /// The Sunday that ends this week, local date at 00:00.
  DateTime get weekEnd =>
      DateTime(weekStart.year, weekStart.month, weekStart.day + 6);
}

/// Returns the local Monday (00:00) of the week containing [date].
DateTime weekStartMonday(DateTime date) =>
    DateTime(date.year, date.month, date.day - (date.weekday - DateTime.monday));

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

/// Splits [items] (newest first) into Monday–Sunday weeks, keeping their order.
List<HistoryWeek<T>> groupByWeek<T>(
  List<T> items, {
  required DateTime Function(T) startOf,
  required Duration? Function(T) lengthOf,
}) {
  final weeks = <HistoryWeek<T>>[];
  for (final item in items) {
    final start = startOf(item);
    final week = weekStartMonday(start);
    final length = lengthOf(item) ?? Duration.zero;
    if (weeks.isNotEmpty && weeks.last.weekStart == week) {
      final last = weeks.removeLast();
      weeks.add(
        HistoryWeek(
          weekStart: week,
          items: [...last.items, item],
          totalTime: last.totalTime + length,
        ),
      );
    } else {
      weeks.add(HistoryWeek(weekStart: week, items: [item], totalTime: length));
    }
  }
  return weeks;
}

/// Formats just the date span of a week, e.g. "Dec 21–27" or "Nov 30–Dec 6".
String formatWeekDateSpan(DateTime weekStart) {
  final end = DateTime(weekStart.year, weekStart.month, weekStart.day + 6);
  final monthDay = DateFormat('MMM d');
  return weekStart.month == end.month
      ? '${monthDay.format(weekStart)}–${end.day}'
      : '${monthDay.format(weekStart)}–${monthDay.format(end)}';
}

/// Formats a week header like "This week · Dec 21–27", "Dec 14–20", or
/// "Nov 30–Dec 6".
String formatWeekRange(DateTime weekStart, {required DateTime now}) {
  final range = formatWeekDateSpan(weekStart);
  return weekStart == weekStartMonday(now) ? 'This week · $range' : range;
}

/// "45 min", "4 h" or "4 h 12 min".
String formatTrainedTime(Duration d) {
  final hours = d.inHours;
  final minutes = d.inMinutes % 60;
  if (hours == 0) return '$minutes min';
  return minutes == 0 ? '$hours h' : '$hours h $minutes min';
}
