import 'package:herculex/core/utils/calendar_dates.dart';

/// How a night compares with the sleep goal, in four steps for the heat map.
enum SleepHeat {
  /// Under 70 % of the goal.
  short,

  /// 70 to under 85 %.
  low,

  /// 85 to under 100 %.
  near,

  /// The goal or more.
  met;

  /// Heuristic: the edges between the four steps.
  static const lowFrom = 0.70;
  static const nearFrom = 0.85;

  static SleepHeat of(double hours, double goalHours) {
    final share = goalHours <= 0 ? 1.0 : hours / goalHours;
    if (share >= 1) return met;
    if (share >= nearFrom) return near;
    if (share >= lowFrom) return low;
    return short;
  }

  String get label => switch (this) {
    short => 'Under 70% of goal',
    low => '70–85%',
    near => '85–100%',
    met => 'Goal met',
  };
}

/// The first day of the week holding [day], at local midnight. Monday unless
/// the user chose another [firstWeekday] (1 = Monday ... 7 = Sunday).
DateTime weekStartOf(DateTime day, {int firstWeekday = DateTime.monday}) =>
    DateTime(
      day.year,
      day.month,
      day.day,
    ).weekStart(firstWeekday: firstWeekday);

/// The seven days of the week holding [day], starting on [firstWeekday].
List<DateTime> weekDaysOf(DateTime day, {int firstWeekday = DateTime.monday}) {
  final start = weekStartOf(day, firstWeekday: firstWeekday);
  return [for (var i = 0; i < 7; i++) start.addDays(i)];
}

/// A month laid out in weeks starting on [firstWeekday]. Days outside the
/// month are null.
List<List<DateTime?>> monthGridOf(
  DateTime month, {
  int firstWeekday = DateTime.monday,
}) {
  final first = DateTime(month.year, month.month);
  final daysIn = DateTime(month.year, month.month + 1, 0).day;
  final cells = <DateTime?>[
    for (var i = 0; i < (first.weekday - firstWeekday) % 7; i++) null,
    for (var d = 1; d <= daysIn; d++) DateTime(month.year, month.month, d),
  ];
  while (cells.length % 7 != 0) {
    cells.add(null);
  }
  return [for (var i = 0; i < cells.length; i += 7) cells.sublist(i, i + 7)];
}

/// The same weekday [weeks] weeks away, never past [latest].
DateTime shiftWeeks(DateTime day, int weeks, {required DateTime latest}) {
  final moved = DateTime(day.year, day.month, day.day).addDays(7 * weeks);
  final cap = DateTime(latest.year, latest.month, latest.day);
  return moved.isAfter(cap) ? cap : moved;
}
