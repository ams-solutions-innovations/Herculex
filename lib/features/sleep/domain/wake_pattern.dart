// When the user usually wakes on each day of the week. Pure Dart.

import 'dart:math' as math;

import 'package:herculex/features/sleep/domain/sleep_record.dart';

/// Shorter than this is a nap, or a night the watch mostly missed.
const wakePatternMinSleep = Duration(hours: 3);

/// Fewer mornings of a weekday than this say nothing about it.
const wakePatternMinNights = 4;

const _day = 24 * 60;

/// The mornings of one weekday. Times are minutes after midnight, and null
/// until there are [wakePatternMinNights].
class WeekdayWake {
  const WeekdayWake({
    required this.weekday,
    required this.nights,
    this.early,
    this.typical,
    this.late,
  });

  /// [DateTime.monday] to [DateTime.sunday].
  final int weekday;
  final int nights;

  /// The median, and the bounds of the middle half of mornings.
  final int? early;
  final int? typical;
  final int? late;
}

/// Seven entries, Monday first.
List<WeekdayWake> wakeByWeekday(Iterable<SleepRecord> records) {
  final byWeekday = <int, List<int>>{};
  for (final r in records) {
    final wake = r.wakeTime;
    final bed = r.bedtime;
    if (wake == null || bed == null) continue;
    if (wake.difference(bed) < wakePatternMinSleep) continue;
    (byWeekday[DateTime.parse(r.dateIso).weekday] ??= []).add(
      wake.hour * 60 + wake.minute,
    );
  }

  // Clock times wrap, so they are compared as offsets from where they cluster:
  // 23:50 and 00:10 are twenty minutes apart, not a day.
  final centre = _circularMean([for (final day in byWeekday.values) ...day]);
  return [
    for (var weekday = DateTime.monday; weekday <= DateTime.sunday; weekday++)
      _summary(weekday, byWeekday[weekday] ?? const [], centre),
  ];
}

WeekdayWake _summary(int weekday, List<int> minutes, int centre) {
  if (minutes.length < wakePatternMinNights) {
    return WeekdayWake(weekday: weekday, nights: minutes.length);
  }
  final offsets = [
    for (final m in minutes) (m - centre + _day ~/ 2) % _day - _day ~/ 2,
  ]..sort();
  int at(double quantile) {
    final position = quantile * (offsets.length - 1);
    final low = offsets[position.floor()];
    final high = offsets[position.ceil()];
    final value = low + (high - low) * (position - position.floor());
    return (centre + value.round()) % _day;
  }

  return WeekdayWake(
    weekday: weekday,
    nights: minutes.length,
    early: at(0.25),
    typical: at(0.5),
    late: at(0.75),
  );
}

int _circularMean(List<int> minutes) {
  if (minutes.isEmpty) return 0;
  var x = 0.0, y = 0.0;
  for (final m in minutes) {
    final angle = m / _day * 2 * math.pi;
    x += math.cos(angle);
    y += math.sin(angle);
  }
  return (math.atan2(y, x) / (2 * math.pi) * _day).round() % _day;
}
