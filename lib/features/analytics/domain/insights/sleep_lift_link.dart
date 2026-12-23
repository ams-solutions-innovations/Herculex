/// Whether the most trained lift goes differently after long and short
/// nights, once the user's own progress is taken out.
library;

import 'dart:math';

import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_inputs.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_trends.dart';
import 'package:herculex/features/analytics/domain/insights/confidence.dart';
import 'package:herculex/features/analytics/domain/insights/insight_note.dart';
import 'package:herculex/features/sleep/domain/intelligence/intelligence_params.dart';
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

/// Sessions are only compared with others from the same stretch of this many
/// days, so progress made over months is never read as sleep.
const _blockDays = 14;

/// Stretches holding both kinds of night, so one change of habit that fell on
/// one change of load is not enough.
const _minBlocks = 2;

/// How often shuffled nights may give as big a difference.
const _maxChance = 0.05;

/// One stretch's lifts, apart by the night before.
typedef _Block = ({List<double> long, List<double> short});

class SleepLiftLink {
  const SleepLiftLink({
    required this.exerciseId,
    required this.lift,
    required this.deltaKg,
    required this.longKg,
    required this.shortKg,
    required this.nLong,
    required this.nShort,
    required this.days,
  });

  final int exerciseId;
  final String lift;

  /// Estimated max after long nights minus after short ones, and each side's
  /// median against the user's own trend line and the fortnight around it.
  final double deltaKg;
  final double longKg;
  final double shortKg;
  final int nLong;
  final int nShort;

  /// The sessions compared, oldest first.
  final List<DateTime> days;

  DateTime get first => days.first;
  DateTime get last => days.last;

  Confidence get confidence {
    final level = confidenceForDays(days);
    final enough = nLong >= _solidEach && nShort >= _solidEach;
    return level == Confidence.solid && !enough ? Confidence.early : level;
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

  final blocks = <int, _Block>{};
  final blockDays = <int, List<DateTime>>{};
  for (var i = 0; i < days.length; i++) {
    final residual = days[i].kg - (meanY + slope * (xs[i] - meanX));
    final index = xs[i] ~/ _blockDays;
    final block = blocks.putIfAbsent(index, () => (long: [], short: []));
    (days[i].hours >= _longHours ? block.long : block.short).add(residual);
    blockDays.putIfAbsent(index, () => []).add(days[i].date);
  }
  // A fortnight with only one kind of night has nothing to compare.
  final mixed = [
    for (final MapEntry(:key, :value) in blocks.entries)
      if (value.long.isNotEmpty && value.short.isNotEmpty) key,
  ];
  if (mixed.length < _minBlocks) return null;
  final compared = [for (final i in mixed) blocks[i]!];
  final (:long, :short) = _sides(compared);
  if (long.length < _minEach || short.length < _minEach) return null;
  final compareDays = [for (final i in mixed) ...blockDays[i]!];
  if (confidenceForDays(compareDays) == Confidence.hidden) return null;

  final longKg = median(long);
  final shortKg = median(short);
  final delta = longKg - shortKg;
  if (delta.abs() < _minDeltaKg) return null;
  final onSide = long.where((v) => delta > 0 ? v > shortKg : v < shortKg);
  if (onSide.length / long.length < _minConsistency) return null;
  if (_chance(compared, delta) > _maxChance) return null;

  return SleepLiftLink(
    exerciseId: lift.exerciseId,
    lift: lift.name,
    deltaKg: delta,
    longKg: longKg,
    shortKg: shortKg,
    nLong: long.length,
    nShort: short.length,
    days: compareDays,
  );
}

/// Every block's lifts taken from the middle of its two sides, then pooled.
_Block _sides(List<_Block> blocks) {
  final long = <double>[];
  final short = <double>[];
  for (final block in blocks) {
    final middle = (median(block.long) + median(block.short)) / 2;
    long.addAll([for (final v in block.long) v - middle]);
    short.addAll([for (final v in block.short) v - middle]);
  }
  return (long: long, short: short);
}

/// How often dealing each block's nights out at random gives a difference as
/// big as [delta]. Seeded, so the same data always says the same.
double _chance(List<_Block> blocks, double delta) {
  const rounds = SleepIntelligenceParams.patternPermutations;
  final random = Random(SleepIntelligenceParams.patternSeed);
  var hits = 0;
  for (var round = 0; round < rounds; round++) {
    final dealt = [for (final block in blocks) _deal(block, random)];
    final (:long, :short) = _sides(dealt);
    // A tolerance so equal differences are not lost to rounding.
    if ((median(long) - median(short)).abs() >= delta.abs() - 1e-9) hits++;
  }
  return (hits + 1) / (rounds + 1);
}

_Block _deal(_Block block, Random random) {
  final all = [...block.long, ...block.short]..shuffle(random);
  return (
    long: all.sublist(0, block.long.length),
    short: all.sublist(block.long.length),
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
