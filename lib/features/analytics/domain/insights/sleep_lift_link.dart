/// Whether the most trained lift goes differently after long and short
/// nights, once the user's own progress is taken out.
library;

import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_inputs.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_trends.dart';
import 'package:herculex/features/analytics/domain/insights/confidence.dart';
import 'package:herculex/features/analytics/domain/insights/insight_note.dart';
import 'package:herculex/features/sleep/domain/intelligence/robust_stats.dart';

const _lookbackDays = 120;

/// A night of this many hours or more is a long one.
const _longHours = 7;

/// Nights of each kind before anything is said, and before it is solid.
const _minEach = 4;
const _solidEach = 6;

/// A smaller difference is within a normal day on a bar.
const _minDeltaKg = 2.5;

/// Share of the long nights that must fall on the difference's side.
const _minConsistency = 0.6;

class SleepLiftLink {
  const SleepLiftLink({
    required this.exerciseId,
    required this.lift,
    required this.deltaKg,
    required this.longKg,
    required this.shortKg,
    required this.nLong,
    required this.nShort,
    required this.first,
    required this.last,
    required this.weeksSeen,
  });

  final int exerciseId;
  final String lift;

  /// Estimated max after long nights minus after short ones, and each side's
  /// median against the user's own trend line.
  final double deltaKg;
  final double longKg;
  final double shortKg;
  final int nLong;
  final int nShort;
  final DateTime first;
  final DateTime last;

  /// Different weeks that held a compared session.
  final int weeksSeen;

  Confidence get confidence {
    final span = confidenceForSpan(first, last);
    final enough =
        nLong >= _solidEach &&
        nShort >= _solidEach &&
        weeksSeen >= solidPatternWeeks;
    return span == Confidence.solid && !enough ? Confidence.early : span;
  }
}

/// Only the first of [lifts], the most trained, is tried: trying every lift
/// would find a difference in one of them by chance.
SleepLiftLink? findSleepLiftLink({
  required List<BriefLift> lifts,
  required List<DayValue> nights,
  required DateTime now,
}) {
  if (lifts.isEmpty) return null;
  final lift = lifts.first;
  final from = now.dateOnly.addDays(-_lookbackDays);
  // A night is filed under the morning it ended on.
  final slept = {for (final n in nights) n.date.dateOnly: n.value};
  final days = [
    for (final p in lift.points)
      if (!p.date.isBefore(from) &&
          !p.date.isAfter(now) &&
          slept.containsKey(p.date.dateOnly))
        (date: p.date.dateOnly, kg: p.value, hours: slept[p.date.dateOnly]!),
  ]..sort((a, b) => a.date.compareTo(b.date));
  if (days.length < 2 * _minEach) return null;
  final first = days.first.date;
  final last = days.last.date;
  if (confidenceForSpan(first, last) == Confidence.hidden) return null;

  // A least-squares line through the lift, so progress over the same weeks is
  // not read as the sleep.
  final xs = [for (final d in days) first.calendarDaysUntil(d.date).toDouble()];
  final meanX = xs.reduce((a, b) => a + b) / xs.length;
  final meanY = days.fold<double>(0, (a, d) => a + d.kg) / days.length;
  var covariance = 0.0;
  var variance = 0.0;
  for (var i = 0; i < days.length; i++) {
    covariance += (xs[i] - meanX) * (days[i].kg - meanY);
    variance += (xs[i] - meanX) * (xs[i] - meanX);
  }
  final slope = variance == 0 ? 0.0 : covariance / variance;

  final long = <double>[];
  final short = <double>[];
  for (var i = 0; i < days.length; i++) {
    final residual = days[i].kg - (meanY + slope * (xs[i] - meanX));
    (days[i].hours >= _longHours ? long : short).add(residual);
  }
  if (long.length < _minEach || short.length < _minEach) return null;

  final longKg = median(long);
  final shortKg = median(short);
  final delta = longKg - shortKg;
  if (delta.abs() < _minDeltaKg) return null;
  final onSide = long.where((v) => delta > 0 ? v > shortKg : v < shortKg);
  if (onSide.length / long.length < _minConsistency) return null;

  return SleepLiftLink(
    exerciseId: lift.exerciseId,
    lift: lift.name,
    deltaKg: delta,
    longKg: longKg,
    shortKg: shortKg,
    nLong: long.length,
    nShort: short.length,
    first: first,
    last: last,
    weeksSeen: {for (final x in xs) x ~/ 7}.length,
  );
}

InsightNote liftNote(SleepLiftLink link, BriefWeightUnit unit) {
  final amount = (link.deltaKg.abs() * unit.perKg).toStringAsFixed(1);
  String against(double kg) =>
      '${signed(kg * unit.perKg, unit.label)} vs your trend';
  return InsightNote(
    id: 'sleep-lift-${link.exerciseId}',
    area: InsightArea.training,
    title: 'Sleep → ${link.lift}',
    sentence:
        'After ${_longHours}h or more of sleep, your ${link.lift} estimated '
        'max was $amount ${unit.label} '
        '${link.deltaKg > 0 ? 'higher' : 'lower'} than after shorter nights.',
    confidence: link.confidence,
    evidence:
        '${weeksLabel(link.first.calendarDaysUntil(link.last))}, '
        '${link.nLong} long and ${link.nShort} short nights',
    rows: [
      (label: 'After ${_longHours}h or more', value: against(link.longKg)),
      (label: 'After less', value: against(link.shortKg)),
    ],
  );
}
