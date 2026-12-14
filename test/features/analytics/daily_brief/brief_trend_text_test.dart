import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_inputs.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_models.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_outlook.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_trend_text.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_trends.dart';
import 'package:intl/intl.dart';

import 'brief_fixtures.dart';

TrendSource _source(TrendKind kind) =>
    trendSources(fullDay()).firstWhere((s) => s.kind == kind);

TrendRead _read(TrendKind kind, [TrendRange range = TrendRange.weeks4]) =>
    readTrend(_source(kind), range, now)!;

/// Weight at [goal], from 82 kg coming down a tenth a day.
TrendRead _weight(double? goal) => readTrend(
  TrendSource(
    kind: TrendKind.weight,
    label: 'Weight',
    points: <DayValue>[for (var i = 27; i >= 0; i--) day(i, 80 + i * 0.1)],
    goal: goal,
    format: (kg) => '${kg.toStringAsFixed(1)} kg',
    formatChange: (kg) => signed(kg, 'kg'),
  ),
  TrendRange.weeks4,
  now,
)!;

void main() {
  test('Insights and Trends give the same goal date', () {
    final trend = _read(TrendKind.weight);
    final line = buildExpectations(fullDay())!.lines.last;

    expect(line.when, 'By ${DateFormat('d MMM').format(trend.goalBy!)}');
  });

  test('each measure has its own key and title', () {
    final sources = trendSources(fullDay());

    expect(sources.map((s) => s.key), [
      'weight',
      'lift-1',
      'lift-2',
      'sleep',
      'protein',
      'restingHr',
    ]);
    expect(trendTitle(sources[1]), 'Bench Press · estimated max');
  });

  test('the line for nights shows the week behind each day', () {
    final sleep = _read(TrendKind.sleep);

    // A week at 6.4 h after three at 7.1 h: the last point is the new week.
    expect(sleep.latest, closeTo(6.4, 0.001));
    expect(sleep.points.first.value, closeTo(7.1, 0.001));
  });

  test('the subline says what changed and where that leads', () {
    expect(
      trendSubline(_read(TrendKind.restingHr)),
      matches(r'^[+−]\d+ bpm over 4 weeks\. If you keep this up: \d+ bpm by '),
    );
  });

  test('goal by: a date, reached, moving away or none', () {
    expect(goalByLabel(_weight(78)), matches(r'^\d{1,2} \w{3}( \d{4})?$'));
    expect(goalByLabel(_weight(90)), 'Moving away');
    expect(goalByLabel(_weight(82)), 'Moving away');
    expect(goalByLabel(_weight(81)), 'Reached');
    expect(goalByLabel(_weight(null)), 'No goal set');
  });

  test('the meaning names the pace and what to do', () {
    expect(
      trendMeaning(_weight(78)),
      'Your weight is moving toward your goal by about 0.5 kg a week. Keep '
      'doing what you are doing.',
    );
    expect(trendMeaning(_weight(null)), contains('Set a goal weight'));
    expect(trendMeaning(_read(TrendKind.sleep)), contains('tonight'));
  });
}
