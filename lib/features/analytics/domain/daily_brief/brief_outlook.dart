/// "If all three go well": what to expect, from fixed formulas over the
/// user's own logs. A line without enough data behind it is left out.
library;

import 'dart:math' as math;

import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_calls.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_inputs.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_models.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_regions.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_trends.dart';
import 'package:herculex/features/programs/domain/session_focus.dart';

/// A region already this recovered has nothing to look forward to.
const _alreadyFresh = 90;

/// How much history a forecast reads, and the least it needs.
const _historyDays = 56;
const _minHistoryDays = 21;
const _minWeighIns = 4;
const _minLiftWeeks = 3;

/// The last reading must be this recent for a line to be drawn from it.
const _freshHistoryDays = 14;

/// How far ahead the weight and strength lines look.
const _aheadDays = 28;

/// A smaller change over four weeks is not worth a promise.
const _minWeightChangeKg = 0.2;
const _minLiftChangeKg = 0.5;

const _maxGoalDays = 364;

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

typedef _WeightPace = ({double perDay, double current, int spanDays});
typedef _LiftPace = ({String name, double perDay, int spanDays});

/// Null when there is nothing honest to say.
Expectations? buildExpectations(DailyBriefInputs inputs) {
  final weight = _weightPace(inputs);
  final goal = inputs.weight.goalKg;
  // Only a change toward the goal is something to look forward to.
  final towardGoal =
      weight != null &&
      goal != null &&
      weight.perDay != 0 &&
      (goal - weight.current).sign == weight.perDay.sign;

  final ahead = <String>[];
  var spanDays = 0;
  if (towardGoal) {
    final gap = goal - weight.current;
    final change = weight.perDay * _aheadDays;
    final capped = change.abs() > gap.abs() ? gap : change;
    if (capped.abs() >= _minWeightChangeKg) {
      ahead.add(signed(capped * inputs.unit.perKg, inputs.unit.label));
      spanDays = weight.spanDays;
    }
  }
  final lift = _liftPace(inputs);
  if (lift != null) {
    final kg = lift.perDay * _aheadDays;
    if (kg >= _minLiftChangeKg) {
      final shown = signed(kg * inputs.unit.perKg, inputs.unit.label);
      ahead.add('$shown on ${lift.name}');
      spanDays = math.max(spanDays, lift.spanDays);
    }
  }

  final lines = <Expectation>[
    ?_tomorrow(inputs),
    if (ahead.isNotEmpty) (when: 'In 4 weeks', text: ahead.join(' and about ')),
  ];
  if (towardGoal) {
    final days = (goal - weight.current) / weight.perDay;
    if (days > 0 && days <= _maxGoalDays) {
      final date = inputs.now.dateOnly.addDays(days.ceil());
      final shown = (goal * inputs.unit.perKg).round();
      lines.add((
        when: 'By ${date.day} ${_months[date.month - 1]}',
        text: 'Your $shown ${inputs.unit.label} goal, at this pace.',
      ));
      spanDays = math.max(spanDays, weight.spanDays);
    }
  }

  if (lines.isEmpty) return null;
  final weeks = spanDays ~/ 7;
  return Expectations(
    lines: lines,
    basis: weeks == 0
        ? 'Estimate from your recent sets.'
        : 'Estimates from your last $weeks weeks of logs. Miss one and the '
              'forecast simply updates.',
  );
}

/// The region that has most to gain by tomorrow and is not trained today.
Expectation? _tomorrow(DailyBriefInputs inputs) {
  final recovery = inputs.recovery;
  if (recovery == null) return null;
  final session = inputs.training.today;
  var focus = session == null || session.isDone ? null : session.focus;
  // Following the call moves the leg day away.
  if (inputs.training.swap != null && focus == SessionFocus.lower) {
    final legs = regionScore(recovery.scores, BodyRegion.legs);
    final upper = regionScore(recovery.scores, BodyRegion.upper);
    if (legs < briefReadyScore && upper >= briefReadyScore) {
      focus = SessionFocus.upper;
    }
  }
  bool trainedToday(BodyRegion region) => switch (focus) {
    null => false,
    SessionFocus.lower => region == BodyRegion.legs,
    SessionFocus.upper ||
    SessionFocus.push ||
    SessionFocus.pull => region == BodyRegion.upper,
    SessionFocus.mixed || SessionFocus.unknown => true,
  };

  BodyRegion? pick;
  var lowest = _alreadyFresh;
  for (final region in BodyRegion.values) {
    if (trainedToday(region)) continue;
    final now = regionScore(recovery.scores, region);
    if (now < lowest) {
      lowest = now;
      pick = region;
    }
  }
  if (pick == null) return null;
  final score = regionScore(recovery.tomorrow, pick);
  return (
    when: 'Tomorrow',
    text:
        '${pick.label} ~$score% recovered'
        '${score >= briefReadyScore ? ', ready to train.' : ', still on the way.'}',
  );
}

/// The slope of the smoothed weight over the last eight weeks.
_WeightPace? _weightPace(DailyBriefInputs inputs) {
  final logs = inputs.weight.logs;
  if (logs.isEmpty) return null;
  final points = smoothedWeight(logs)..sort((a, b) => a.date.compareTo(b.date));
  if (points.isEmpty) return null;
  final last = points.last;
  if (last.date.calendarDaysUntil(inputs.now) > _freshHistoryDays) return null;
  final recent = [
    for (final p in points)
      if (p.date.calendarDaysUntil(last.date) <= _historyDays) p,
  ];
  final span = recent.first.date.calendarDaysUntil(last.date);
  if (span < _minHistoryDays || recent.length < _minWeighIns) return null;
  return (
    perDay: (last.value - recent.first.value) / span,
    current: last.value,
    spanDays: span,
  );
}

/// The first of the top lifts with enough history, fitted by least squares on
/// its best of each week.
_LiftPace? _liftPace(DailyBriefInputs inputs) {
  for (final lift in inputs.lifts.take(2)) {
    final weekly = <int, DayValue>{};
    for (final p in lift.points) {
      final ago = p.date.calendarDaysUntil(inputs.now);
      if (ago < 0 || ago > _historyDays) continue;
      final best = weekly[ago ~/ 7];
      if (best == null || p.value > best.value) weekly[ago ~/ 7] = p;
    }
    if (weekly.length < _minLiftWeeks) continue;
    final points = weekly.values.toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    final first = points.first.date;
    final span = first.calendarDaysUntil(points.last.date);
    if (span < _minHistoryDays ||
        points.last.date.calendarDaysUntil(inputs.now) > _freshHistoryDays) {
      continue;
    }
    final xs = [for (final p in points) first.calendarDaysUntil(p.date)];
    final meanX = xs.fold<double>(0, (a, x) => a + x) / xs.length;
    final meanY = points.fold<double>(0, (a, p) => a + p.value) / points.length;
    var top = 0.0;
    var bottom = 0.0;
    for (var i = 0; i < points.length; i++) {
      top += (xs[i] - meanX) * (points[i].value - meanY);
      bottom += (xs[i] - meanX) * (xs[i] - meanX);
    }
    if (bottom == 0) continue;
    return (name: lift.name, perDay: top / bottom, spanDays: span);
  }
  return null;
}
