// Sleep over a longer stretch: bucketed averages and how they compare with the
// stretch before. Pure Dart.

import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/features/sleep/domain/intelligence/iso_day.dart';

enum SleepTrendRange {
  month('30D', 30),
  quarter('90D', 90),
  year('1Y', 365),
  all('All', null);

  const SleepTrendRange(this.label, this.days);

  final String label;

  /// Null for everything recorded.
  final int? days;
}

/// One point of the chart: a night, a week or a month.
class SleepTrendBucket {
  const SleepTrendBucket({
    required this.fromIso,
    required this.nights,
    this.averageHours,
  });

  final String fromIso;
  final int nights;

  /// Null when nothing was recorded: a gap, never a zero.
  final double? averageHours;
}

class SleepTrend {
  const SleepTrend({
    required this.range,
    required this.buckets,
    this.averageHours,
    this.changeMinutes,
  });

  final SleepTrendRange range;
  final List<SleepTrendBucket> buckets;

  /// The average night of the whole range.
  final double? averageHours;

  /// Against the stretch of the same length before, or null when that one has
  /// too few nights to say.
  final int? changeMinutes;
}

/// A previous stretch needs at least one night in this many to be compared
/// with (heuristic).
const _comparisonShare = 4;

String _monthStart(String iso) => '${iso.substring(0, 7)}-01';

String _weekStart(String iso) => addIsoDays(iso, 1 - isoWeekday(iso));

/// [hoursByNight] is keyed by `dateIso`; nights after [todayIso] are ignored.
SleepTrend sleepTrend(
  Map<String, double> hoursByNight, {
  required SleepTrendRange range,
  required String todayIso,
}) {
  final known = [
    for (final iso in hoursByNight.keys)
      if (iso.compareTo(todayIso) <= 0) iso,
  ]..sort();
  final days = range.days;
  final fromIso = days != null
      ? addIsoDays(todayIso, 1 - days)
      : known.isEmpty
      ? todayIso
      : known.first;

  final grouped = <String, List<double>>{};
  final keys = <String>[];
  for (
    var iso = fromIso;
    iso.compareTo(todayIso) <= 0;
    iso = addIsoDays(iso, 1)
  ) {
    final key = switch (range) {
      SleepTrendRange.month => iso,
      SleepTrendRange.quarter => _weekStart(iso),
      SleepTrendRange.year || SleepTrendRange.all => _monthStart(iso),
    };
    final bucket = grouped.putIfAbsent(key, () {
      keys.add(key);
      return [];
    });
    final hours = hoursByNight[iso];
    if (hours != null) bucket.add(hours);
  }

  double? mean(List<double> v) =>
      v.isEmpty ? null : v.reduce((a, b) => a + b) / v.length;

  final current = [for (final k in keys) ...grouped[k]!];
  final average = mean(current);

  int? change;
  if (days != null && average != null) {
    final beforeFrom = parseIsoDay(fromIso).addDays(-days);
    final before = <double>[];
    for (var i = 0; i < days; i++) {
      final hours = hoursByNight[formatIsoDay(beforeFrom.addDays(i))];
      if (hours != null) before.add(hours);
    }
    if (before.length * _comparisonShare >= days) {
      change = ((average - mean(before)!) * 60).round();
    }
  }

  return SleepTrend(
    range: range,
    buckets: [
      for (final k in keys)
        SleepTrendBucket(
          fromIso: k,
          nights: grouped[k]!.length,
          averageHours: mean(grouped[k]!),
        ),
    ],
    averageHours: average,
    changeMinutes: change,
  );
}
