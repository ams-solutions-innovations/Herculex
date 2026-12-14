import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_inputs.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_models.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_outlook.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_trends.dart';

import 'brief_fixtures.dart';

/// A value for each of the last [days] days, from [start] changing by [step].
List<DayValue> _line(int days, double start, double step) => [
  for (var i = days - 1; i >= 0; i--) day(i, start + (days - 1 - i) * step),
];

TrendRead? _read(
  List<DayValue> points, {
  TrendKind kind = TrendKind.lift,
  double? goal,
  bool goalIsFloor = false,
  bool? higherIsBetter = true,
}) => readTrend(
  TrendSource(
    kind: kind,
    label: 'x',
    points: points,
    goal: goal,
    goalIsFloor: goalIsFloor,
    higherIsBetter: higherIsBetter,
    format: (v) => v.toStringAsFixed(1),
    formatChange: (v) => signed(v, 'u'),
  ),
  TrendRange.weeks4,
  now,
);

void main() {
  test('a change under one percent is flat', () {
    final trend = _read(_line(28, 100, 0.02))!;

    expect(trend.status, TrendStatus.flat);
    expect(trend.word, 'Stalled');
    expect(trend.forecast, isNull);
  });

  test('direction is read against what is good for the measure', () {
    expect(_read(_line(28, 100, 0.5))!.word, 'Up');
    expect(_read(_line(28, 100, -0.5))!.word, 'Slipping');
    expect(
      _read(
        _line(28, 60, -0.2),
        kind: TrendKind.restingHr,
        higherIsBetter: false,
      )!.word,
      'Better',
    );
  });

  test('toward a goal weight is good in either direction', () {
    TrendRead weightTo(double goal, double step) =>
        _read(_line(28, 80, step), kind: TrendKind.weight, goal: goal)!;

    expect(weightTo(75, -0.1).word, 'On track');
    expect(weightTo(85, 0.1).word, 'On track');
    expect(weightTo(75, 0.1).word, 'Off track');
  });

  test('easing down while still over a floor is not slipping', () {
    final trend = _read(
      _line(28, 9, -0.02),
      kind: TrendKind.sleep,
      goal: 8,
      goalIsFloor: true,
    )!;

    expect(trend.status, TrendStatus.good);
  });

  test('under two weeks of history reads nothing', () {
    expect(_read(_line(10, 100, 1)), isNull);
    expect(_read(const []), isNull);
  });

  test('a forecast needs three weeks', () {
    expect(_read(_line(18, 100, 0.5))!.forecast, isNull);
    final trend = _read(_line(28, 100, 0.5))!;
    expect(trend.forecast!.value, greaterThan(trend.latest));
    expect(trend.forecast!.date, today.addDays(28));
  });

  test('the forecast stops at the goal weight and dates it', () {
    final trend = _read(_line(28, 80, -0.1), kind: TrendKind.weight, goal: 77)!;

    expect(trend.forecast!.value, 77);
    expect(trend.goalBy, isNotNull);
  });

  test('expectations hide a line with under three weeks behind it', () {
    final short = DailyBriefInputs(
      now: now,
      weight: BriefWeight(goalKg: 75, logs: _line(12, 82, -0.1)),
      lifts: [
        BriefLift(exerciseId: 1, name: 'Bench', points: _line(12, 90, 0.5)),
      ],
    );

    expect(buildExpectations(short), isNull);
  });

  test('a weight moving away from the goal is promised nothing', () {
    final away = DailyBriefInputs(
      now: now,
      weight: BriefWeight(goalKg: 75, logs: _line(40, 80, 0.1)),
    );

    expect(buildExpectations(away), isNull);
  });
}
