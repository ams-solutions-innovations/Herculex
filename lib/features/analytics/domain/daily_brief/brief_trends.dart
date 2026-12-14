/// Where things are heading: each measure against itself, green toward the
/// user's goal. Forecasts continue the line and need three weeks to exist.
library;

import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_inputs.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_models.dart';
import 'package:herculex/features/nutrition/domain/tdee_trend.dart';
import 'package:herculex/features/sleep/domain/sleep_duration_format.dart';

enum TrendRange {
  weeks4('4 weeks', 28, 28),
  months3('3 months', 91, 42),
  year('1 year', 365, 91);

  const TrendRange(this.label, this.days, this.forecastDays);

  final String label;
  final int days;

  /// How far "if you keep this up" reaches.
  final int forecastDays;
}

/// A change under this share of the starting value is flat.
const _flatShare = 0.01;

/// The shortest stretch a direction is read from, and a forecast drawn from.
const _minSpanDays = 14;
const _minForecastSpanDays = 21;

/// Days averaged at each end, so one odd day does not set the direction.
const _edgeDays = 7;

/// A goal further off than this is not given a date.
const _maxGoalDays = 364;

/// One measure's whole history.
class TrendSource {
  const TrendSource({
    required this.kind,
    required this.label,
    required this.points,
    required this.format,
    required this.formatChange,
    String Function(double change)? formatPace,
    this.goal,
    this.goalIsFloor = false,
    this.higherIsBetter,
    this.exerciseId,
  }) : formatPace = formatPace ?? formatChange;

  final TrendKind kind;
  final String label;
  final List<DayValue> points;
  final double? goal;

  /// Reaching the goal or passing it is good (sleep, protein), unlike a goal
  /// weight, which can be overshot.
  final bool goalIsFloor;

  /// Which way is good when there is no goal. Null when neither is.
  final bool? higherIsBetter;
  final int? exerciseId;

  /// A value, and a signed change, in the user's units.
  final String Function(double value) format;
  final String Function(double change) formatChange;

  /// A change per week, which is small enough to need a decimal.
  final String Function(double change) formatPace;

  /// Names this measure in a route.
  String get key => exerciseId == null ? kind.name : '${kind.name}-$exerciseId';
}

/// One source read over one range.
class TrendRead {
  const TrendRead({
    required this.source,
    required this.range,
    required this.points,
    required this.latest,
    required this.change,
    required this.perWeek,
    required this.status,
    this.forecast,
    this.goalBy,
  });

  final TrendSource source;
  final TrendRange range;

  /// What the chart draws, oldest first.
  final List<DayValue> points;
  final double latest;
  final double change;
  final double perWeek;
  final TrendStatus status;

  /// Where the line ends if it keeps going, [TrendRange.forecastDays] on.
  final DayValue? forecast;
  final DateTime? goalBy;

  String get word => switch ((source.kind, status)) {
    (TrendKind.weight, TrendStatus.good) => 'On track',
    (TrendKind.weight, TrendStatus.bad) => 'Off track',
    (TrendKind.weight || TrendKind.lift, TrendStatus.flat) => 'Stalled',
    (TrendKind.lift, TrendStatus.good) => 'Up',
    (TrendKind.lift, TrendStatus.bad) => 'Slipping',
    (_, TrendStatus.flat) => 'Steady',
    (_, TrendStatus.good) => 'Better',
    (_, TrendStatus.bad) => 'Slipping',
    (_, TrendStatus.neutral) => change > 0 ? 'Up' : 'Down',
  };
}

/// Null when the range holds less than two weeks of history.
TrendRead? readTrend(TrendSource source, TrendRange range, DateTime now) {
  final today = now.dateOnly;
  final from = today.addDays(-range.days);
  final points = [
    for (final p in source.points)
      if (!p.date.isBefore(from) && !p.date.isAfter(now)) p,
  ]..sort((a, b) => a.date.compareTo(b.date));
  if (points.length < 2) return null;
  final span = points.first.date.calendarDaysUntil(points.last.date);
  if (span < _minSpanDays) return null;

  double mean(Iterable<DayValue> of) =>
      of.fold<double>(0, (a, p) => a + p.value) / of.length;
  final start = mean(
    points.where(
      (p) => points.first.date.calendarDaysUntil(p.date) < _edgeDays,
    ),
  );
  final end = mean(
    points.where((p) => p.date.calendarDaysUntil(points.last.date) < _edgeDays),
  );
  final change = end - start;
  final perWeek = change / span * 7;
  final status = _status(source, start, end);
  final flat = status == TrendStatus.flat;
  final enough = span >= _minForecastSpanDays && !flat;

  final drawn = switch (source.kind) {
    TrendKind.weight || TrendKind.lift => points,
    _ => _weeklyMean(points),
  };
  // Ahead from the number on screen, so the two add up.
  final latest = drawn.last.value;

  DayValue? forecast;
  DateTime? goalBy;
  if (enough) {
    var value = latest + perWeek / 7 * range.forecastDays;
    final goal = source.goal;
    if (goal != null &&
        status == TrendStatus.good &&
        (goal - latest) * perWeek > 0) {
      final days = (goal - latest) / perWeek * 7;
      if (days <= _maxGoalDays) goalBy = today.addDays(days.ceil());
      // A goal weight is where the line stops, not somewhere to sail past.
      if (!source.goalIsFloor &&
          (goal - latest).abs() < (value - latest).abs()) {
        value = goal;
      }
    }
    forecast = (date: today.addDays(range.forecastDays), value: value);
  }

  return TrendRead(
    source: source,
    range: range,
    points: drawn,
    latest: latest,
    change: change,
    perWeek: perWeek,
    status: status,
    forecast: forecast,
    goalBy: goalBy,
  );
}

/// Nights, meals and pulse jump from day to day, so their line shows the week
/// behind each day.
List<DayValue> _weeklyMean(List<DayValue> points) => [
  for (var i = 0; i < points.length; i++) _meanUpTo(points, i),
];

DayValue _meanUpTo(List<DayValue> points, int i) {
  final day = points[i].date;
  var sum = 0.0;
  var count = 0;
  for (var j = i; j >= 0; j--) {
    if (points[j].date.calendarDaysUntil(day) >= _edgeDays) break;
    sum += points[j].value;
    count++;
  }
  return (date: day, value: sum / count);
}

TrendStatus _status(TrendSource source, double start, double end) {
  final change = end - start;
  if (start != 0 && change.abs() / start.abs() < _flatShare) {
    return TrendStatus.flat;
  }
  if (change == 0) return TrendStatus.flat;
  final goal = source.goal;
  if (goal != null) {
    final good = source.goalIsFloor
        ? end >= goal || change > 0
        : (end - goal).abs() < (start - goal).abs();
    return good ? TrendStatus.good : TrendStatus.bad;
  }
  final higher = source.higherIsBetter;
  if (higher == null) return TrendStatus.neutral;
  return (change > 0) == higher ? TrendStatus.good : TrendStatus.bad;
}

/// "+2.5 kg" or "−1.6 kg", with a real minus sign.
String signed(double value, String unit, {int decimals = 1}) {
  final text = value.abs().toStringAsFixed(decimals);
  final sign = value < 0 && double.parse(text) != 0 ? '−' : '+';
  return '$sign$text $unit';
}

/// The bodyweight trend: the same smoothed line the adaptive TDEE reads.
List<DayValue> smoothedWeight(List<DayValue> logs) {
  final series = TrendSeries.fromLogs([
    for (final l in logs) WeightLog(l.date, l.value),
  ]);
  if (series.isEmpty) return const [];
  return [
    for (final l in logs)
      if (!l.date.dateOnly.isBefore(series.firstDate))
        (date: l.date.dateOnly, value: series.valueOn(l.date)),
  ];
}

/// Weight, the two most trained lifts, sleep, protein and resting heart rate,
/// whichever have data.
List<TrendSource> trendSources(DailyBriefInputs inputs) {
  final unit = inputs.unit;
  String load(double kg) =>
      '${(kg * unit.perKg).toStringAsFixed(1)} ${unit.label}';
  String loadChange(double kg) => signed(kg * unit.perKg, unit.label);
  final sleep = inputs.sleep;
  final food = inputs.food;
  return [
    if (inputs.weight.logs.isNotEmpty)
      TrendSource(
        kind: TrendKind.weight,
        label: 'Weight',
        points: smoothedWeight(inputs.weight.logs),
        goal: inputs.weight.goalKg,
        format: load,
        formatChange: loadChange,
      ),
    for (final lift in inputs.lifts.take(2))
      TrendSource(
        kind: TrendKind.lift,
        label: lift.name,
        points: lift.points,
        higherIsBetter: true,
        exerciseId: lift.exerciseId,
        format: load,
        formatChange: loadChange,
      ),
    if (sleep != null && sleep.nights.isNotEmpty)
      TrendSource(
        kind: TrendKind.sleep,
        label: 'Sleep',
        points: sleep.nights,
        goal: sleep.needHours,
        goalIsFloor: true,
        format: formatSleepDuration,
        formatChange: (h) => signed(h * 60, 'min', decimals: 0),
      ),
    if (food != null && food.days.isNotEmpty)
      TrendSource(
        kind: TrendKind.protein,
        label: 'Protein',
        // Today is still being eaten.
        points: [
          for (final d in food.days)
            if (d.date.calendarDaysUntil(inputs.now) > 0)
              (date: d.date, value: d.proteinG),
        ],
        goal: food.proteinTargetG > 0 ? food.proteinTargetG : null,
        goalIsFloor: true,
        higherIsBetter: true,
        format: (g) => '${g.round()} g',
        formatChange: (g) => signed(g, 'g', decimals: 0),
        formatPace: (g) => signed(g, 'g'),
      ),
    if (inputs.restingHr.isNotEmpty)
      TrendSource(
        kind: TrendKind.restingHr,
        label: 'Resting heart rate',
        points: inputs.restingHr,
        higherIsBetter: false,
        format: (bpm) => '${bpm.round()} bpm',
        formatChange: (bpm) => signed(bpm, 'bpm', decimals: 0),
        formatPace: (bpm) => signed(bpm, 'bpm'),
      ),
  ];
}
