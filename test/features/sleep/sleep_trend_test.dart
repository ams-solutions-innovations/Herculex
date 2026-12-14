import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/sleep/domain/intelligence/iso_day.dart';
import 'package:herculex/features/sleep/domain/sleep_trend.dart';

/// [hours] on each of the [days] nights ending [endIso].
Map<String, double> _run(String endIso, int days, double hours) => {
  for (var i = 0; i < days; i++) addIsoDays(endIso, -i): hours,
};

void main() {
  // A Wednesday.
  const today = '2026-12-09';

  test('90 days are bucketed by week, starting on Mondays', () {
    final trend = sleepTrend(
      _run(today, 90, 7),
      range: SleepTrendRange.quarter,
      todayIso: today,
    );

    expect(trend.buckets.last.fromIso, '2026-12-07');
    expect(trend.buckets.last.nights, 3);
    expect(trend.buckets.map((b) => b.nights).fold(0, (a, b) => a + b), 90);
    expect(trend.averageHours, 7);
  });

  test('a year and everything are bucketed by month', () {
    final year = sleepTrend(
      _run(today, 40, 7),
      range: SleepTrendRange.year,
      todayIso: today,
    );
    expect(year.buckets.first.fromIso, '2025-12-01');
    expect(year.buckets.last.fromIso, '2026-12-01');
    expect(year.buckets.length, 13);

    final all = sleepTrend(
      _run(today, 40, 7),
      range: SleepTrendRange.all,
      todayIso: today,
    );
    expect(all.buckets.map((b) => b.fromIso), [
      '2026-10-01',
      '2026-11-01',
      '2026-12-01',
    ]);
    expect(all.changeMinutes, isNull, reason: 'nothing came before it');
  });

  test('a stretch without nights is a gap, never a zero', () {
    final trend = sleepTrend(
      {today: 7, '2026-10-01': 6},
      range: SleepTrendRange.all,
      todayIso: today,
    );

    final november = trend.buckets.firstWhere((b) => b.fromIso == '2026-11-01');
    expect(november.nights, 0);
    expect(november.averageHours, isNull);
  });

  test('compares with the stretch of the same length before', () {
    final nights = {
      ..._run(today, 90, 7),
      ..._run(addIsoDays(today, -90), 90, 7.2),
    };

    final trend = sleepTrend(
      nights,
      range: SleepTrendRange.quarter,
      todayIso: today,
    );

    expect(trend.changeMinutes, -12);
  });

  test('says nothing when the stretch before has too few nights', () {
    final nights = {
      ..._run(today, 90, 7),
      ..._run(addIsoDays(today, -90), 22, 8),
    };

    expect(
      sleepTrend(
        nights,
        range: SleepTrendRange.quarter,
        todayIso: today,
      ).changeMinutes,
      isNull,
    );
  });

  test('the month view has one point per night and ignores the future', () {
    final trend = sleepTrend(
      {today: 7, addIsoDays(today, 1): 9},
      range: SleepTrendRange.month,
      todayIso: today,
    );

    expect(trend.buckets, hasLength(30));
    expect(trend.averageHours, 7);
  });

  test('no nights at all gives empty buckets and no average', () {
    final trend = sleepTrend(
      const {},
      range: SleepTrendRange.all,
      todayIso: today,
    );

    expect(trend.averageHours, isNull);
    expect(trend.buckets.single.averageHours, isNull);
  });
}
