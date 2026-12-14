/// What has gone well lately, the user compared only with themselves. Each
/// detector has a minimum, so a single good day is not a win.
library;

import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_calls.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_inputs.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_models.dart';

const winsShown = 4;

const _proteinStreakMin = 3;

/// A day counts when it reaches this share of the protein target.
const _proteinHit = 0.95;
const _loggingStreakMin = 7;
const _earlyNightsMin = 5;

/// A bedtime from this hour to midnight is "before midnight".
const _eveningFromHour = 18;

/// A new best is recent for this long.
const _newBestDays = 14;

/// Scored nights a week needs, and earlier weeks to be compared with.
const _weekMinNights = 5;
const _earlierWeeksMin = 3;
const _weeksLookedBack = 12;

/// Newest and rarest first, at most [winsShown].
List<Win> detectWins(DailyBriefInputs inputs) => [
  ?_newBest(inputs),
  ?_bestSleepWeek(inputs),
  ?_proteinStreak(inputs),
  ?_earlyNights(inputs),
  ?_loggingStreak(inputs),
].take(winsShown).toList();

/// Consecutive days passing [test], ending today, or yesterday while today is
/// still open.
int _streak(DateTime now, Set<DateTime> passed) {
  var day = now.dateOnly;
  if (!passed.contains(day)) day = day.addDays(-1);
  var count = 0;
  while (passed.contains(day)) {
    count++;
    day = day.addDays(-1);
  }
  return count;
}

Win? _proteinStreak(DailyBriefInputs inputs) {
  final food = inputs.food;
  if (food == null || food.proteinTargetG <= 0) return null;
  final count = _streak(inputs.now, {
    for (final d in food.days)
      if (d.proteinG >= food.proteinTargetG * _proteinHit) d.date.dateOnly,
  });
  if (count < _proteinStreakMin) return null;
  return Win(
    kind: WinKind.proteinStreak,
    title: '$count days on protein',
    line: 'You hit your protein target $count days in a row.',
  );
}

Win? _loggingStreak(DailyBriefInputs inputs) {
  final count = _streak(inputs.now, {
    for (final d in inputs.food?.days ?? const <FoodDay>[]) d.date.dateOnly,
  });
  if (count < _loggingStreakMin) return null;
  return Win(
    kind: WinKind.loggingStreak,
    title: '$count days logged',
    line: "You've logged food $count days in a row.",
  );
}

Win? _earlyNights(DailyBriefInputs inputs) {
  // Only an evening time counts: one past midnight is a late night.
  final nights = <DateTime>{
    for (final b in inputs.sleep?.bedtimes ?? const <DateTime>[])
      if (b.hour >= _eveningFromHour &&
          isWithin(b, inputs.now, briefFreshDays + 1))
        b.dateOnly,
  };
  if (nights.length < _earlyNightsMin) return null;
  return Win(
    kind: WinKind.earlyNights,
    title: 'Early nights',
    line:
        'In bed before midnight ${nights.length.clamp(0, briefFreshDays)} of '
        'the last $briefFreshDays nights.',
  );
}

Win? _newBest(DailyBriefInputs inputs) {
  ({String name, double kg, double gain})? best;
  for (final lift in inputs.lifts) {
    double? before;
    double? recent;
    var earlier = 0;
    for (final p in lift.points) {
      if (isWithin(p.date, inputs.now, _newBestDays)) {
        if (recent == null || p.value > recent) recent = p.value;
      } else {
        earlier++;
        if (before == null || p.value > before) before = p.value;
      }
    }
    // Two earlier sessions, so a lift tried once before is not a record.
    if (recent == null || before == null || earlier < 2) continue;
    final gain = (recent - before) / before;
    if (gain <= 0 || (best != null && gain <= best.gain)) continue;
    best = (name: lift.name, kg: recent, gain: gain);
  }
  if (best == null) return null;
  final shown = (best.kg * inputs.unit.perKg).round();
  return Win(
    kind: WinKind.newBest,
    title: 'New best',
    line:
        '${best.name}: $shown ${inputs.unit.label} estimated max, your '
        'highest yet.',
  );
}

Win? _bestSleepWeek(DailyBriefInputs inputs) {
  final weeks = <int, List<double>>{};
  for (final s in inputs.sleep?.scores ?? const <DayValue>[]) {
    final ago = s.date.calendarDaysUntil(inputs.now);
    if (ago < 0 || ago >= 7 * _weeksLookedBack) continue;
    (weeks[ago ~/ 7] ??= []).add(s.value);
  }
  double? average(int week) {
    final scores = weeks[week];
    if (scores == null || scores.length < _weekMinNights) return null;
    return scores.fold<double>(0, (a, b) => a + b) / scores.length;
  }

  final latest = average(0);
  final earlier = [for (var w = 1; w < _weeksLookedBack; w++) ?average(w)];
  if (latest == null ||
      earlier.length < _earlierWeeksMin ||
      earlier.any((a) => a >= latest)) {
    return null;
  }
  return Win(
    kind: WinKind.bestSleepWeek,
    title: 'Your best sleep week',
    line: 'Average sleep score ${latest.round()} over the last 7 days.',
  );
}
