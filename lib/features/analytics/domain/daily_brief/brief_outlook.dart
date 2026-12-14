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

/// What a promise needs behind it, on top of the three weeks every forecast
/// needs, and how recent the last reading must be.
const _minWeighIns = 4;
const _minLiftWeeks = 3;
const _freshHistoryDays = 14;

/// A smaller change over four weeks is not worth a promise.
const _minWeightChangeKg = 0.2;
const _minLiftChangeKg = 0.5;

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

/// Null when there is nothing honest to say.
Expectations? buildExpectations(DailyBriefInputs inputs) {
  final sources = trendSources(inputs);
  final weight = sources
      .where((s) => s.kind == TrendKind.weight && s.goal != null)
      .map((s) => _promise(inputs, s))
      .nonNulls
      .where((r) => r.points.length >= _minWeighIns)
      .firstOrNull;
  final lift = sources
      .where((s) => s.kind == TrendKind.lift)
      .map((s) => _promise(inputs, s))
      .nonNulls
      .where((r) => _weeksTrained(r, inputs.now) >= _minLiftWeeks)
      .firstOrNull;

  final ahead = <String>[];
  var spanDays = 0;
  void add(TrendRead read, double atLeast, String of) {
    final change = read.forecast!.value - read.latest;
    if (change.abs() < atLeast) return;
    ahead.add('${read.source.formatChange(change)} $of');
    spanDays = math.max(spanDays, _span(read));
  }

  if (weight != null) add(weight, _minWeightChangeKg, 'on the scale');
  if (lift != null) add(lift, _minLiftChangeKg, 'on ${lift.source.label}');

  final lines = <Expectation>[
    ?_tomorrow(inputs),
    if (ahead.isNotEmpty) (when: 'In 4 weeks', text: ahead.join(' and about ')),
  ];
  final date = weight?.goalBy;
  if (weight != null && date != null) {
    final goal = (weight.source.goal! * inputs.unit.perKg).round();
    lines.add((
      when: 'By ${date.day} ${_months[date.month - 1]}',
      text: 'Your $goal ${inputs.unit.label} goal, at this pace.',
    ));
    spanDays = math.max(spanDays, _span(weight));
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

/// The Trends page's own four-week reading, so the two never disagree. Null
/// unless it is moving the right way and can be carried forward.
TrendRead? _promise(DailyBriefInputs inputs, TrendSource source) {
  final read = readTrend(source, TrendRange.weeks4, inputs.now);
  if (read == null || read.status != TrendStatus.good) return null;
  final stale =
      read.points.last.date.calendarDaysUntil(inputs.now) > _freshHistoryDays;
  return read.forecast == null || stale ? null : read;
}

int _span(TrendRead read) =>
    read.points.first.date.calendarDaysUntil(read.points.last.date);

int _weeksTrained(TrendRead read, DateTime now) =>
    {for (final p in read.points) p.date.calendarDaysUntil(now) ~/ 7}.length;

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
