import 'package:herculex/core/utils/calendar_dates.dart';

enum WorkoutRepeatUnit { day, week, month, year }

/// A date-only recurrence. A monthly or yearly occurrence skips months that
/// do not have the selected day, keeping the original calendar anchor.
class WorkoutRecurrence {
  const WorkoutRecurrence({
    required this.unit,
    this.interval = 1,
    this.weekdays = const {},
    this.until,
    this.count,
  });

  final WorkoutRepeatUnit unit;
  final int interval;
  final Set<int> weekdays;
  final DateTime? until;
  final int? count;

  Iterable<DateTime> dates(DateTime start) sync* {
    if (interval < 1 || (count != null && count! < 1)) return;
    final first = start.dateOnly;
    final last = until?.dateOnly;
    var emitted = 0;
    for (final date in _candidates(first)) {
      if (last != null && date.isAfter(last)) break;
      yield date;
      emitted++;
      if (emitted == count) break;
    }
  }

  Iterable<DateTime> _candidates(DateTime start) sync* {
    switch (unit) {
      case WorkoutRepeatUnit.day:
        for (var day = start; day.year < 9999; day = day.addDays(interval)) {
          yield day;
        }
      case WorkoutRepeatUnit.week:
        final days = (weekdays.isEmpty ? [start.weekday] : weekdays.toList())
          ..sort();
        for (
          var week = start.weekStart();
          week.year < 9999;
          week = week.addDays(interval * 7)
        ) {
          for (final weekday in days) {
            final day = week.addDays(weekday - DateTime.monday);
            if (!day.isBefore(start)) yield day;
          }
        }
      case WorkoutRepeatUnit.month || WorkoutRepeatUnit.year:
        final step = unit == WorkoutRepeatUnit.month ? interval : interval * 12;
        for (var offset = 0; ; offset += step) {
          final month = DateTime(start.year, start.month + offset);
          if (month.year >= 9999) break;
          final day = DateTime(month.year, month.month, start.day);
          if (day.month == month.month) yield day;
        }
    }
  }

  Map<String, Object> toJson() => {
    'unit': unit.name,
    'interval': interval,
    if (weekdays.isNotEmpty) 'weekdays': weekdays.toList()..sort(),
    if (until != null) 'until': until!.toIso8601String(),
    if (count != null) 'count': count!,
  };

  static WorkoutRecurrence? fromJson(Object? value) {
    if (value is! Map<String, dynamic>) return null;
    final unit = WorkoutRepeatUnit.values
        .where((u) => u.name == value['unit'])
        .firstOrNull;
    final interval = value['interval'];
    final count = value['count'];
    final until = value['until'];
    if (unit == null ||
        interval is! int ||
        interval < 1 ||
        (count != null && (count is! int || count < 1)) ||
        (until != null &&
            (until is! String || DateTime.tryParse(until) == null))) {
      return null;
    }
    final days = value['weekdays'];
    return WorkoutRecurrence(
      unit: unit,
      interval: interval,
      weekdays: days is List
          ? days.whereType<int>().where((d) => d >= 1 && d <= 7).toSet()
          : const {},
      until: until is String ? DateTime.tryParse(until) : null,
      count: count as int?,
    );
  }
}
