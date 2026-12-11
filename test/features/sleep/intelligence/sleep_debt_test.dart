import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/sleep/domain/intelligence/night_features.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_debt.dart';

import 'fixtures.dart';

NightFeatures _slept(String iso, double hours, {bool manual = false}) =>
    NightFeatures(dateIso: iso, totalSleepMin: hours * 60, isManual: manual);

/// Nights ending on [endIso], oldest first, with the given hours.
List<NightFeatures> _hours(
  List<double?> hours,
  String endIso, {
  bool manual = false,
}) {
  final end = dateOf(endIso);
  return [
    for (var i = 0; i < hours.length; i++)
      if (hours[i] != null)
        _slept(
          isoOf(
            DateTime(end.year, end.month, end.day - (hours.length - 1 - i)),
          ),
          hours[i]!,
          manual: manual,
        ),
  ];
}

void main() {
  const asOf = '2026-12-08';

  test('a night at need adds no debt', () {
    final r = computeSleepDebt(
      _hours([8, 8, 8, 8], asOf),
      needHours: 8,
      asOfIso: asOf,
    );
    expect(r.debtHours, 0);
  });

  test('a night above need never makes the debt negative', () {
    final r = computeSleepDebt(
      _hours([10, 10], asOf),
      needHours: 8,
      asOfIso: asOf,
    );
    expect(r.debtHours, 0);
  });

  test('seven nights one hour short build 4.53 hours of debt', () {
    final r = computeSleepDebt(
      _hours([7, 7, 7, 7, 7, 7, 7], asOf),
      needHours: 8,
      asOfIso: asOf,
    );
    expect(r.debtHours, closeTo(4.53, 0.01));
  });

  test('one long night does not erase a week of debt', () {
    final r = computeSleepDebt(
      _hours([7, 7, 7, 7, 7, 7, 7, 10], asOf),
      needHours: 8,
      asOfIso: asOf,
    );
    expect(r.debtHours, greaterThan(1.5));
    expect(r.debtHours, lessThan(2.5));
  });

  test('a missing night only decays the debt', () {
    final r = computeSleepDebt(
      _hours([7, 7, 7, null, 8], asOf),
      needHours: 8,
      asOfIso: asOf,
    );
    // 14-night window: 5 nights fall inside the data, the rest are missing.
    expect(r.missingNights, 10);
    final full = computeSleepDebt(
      _hours([7, 7, 7], '2026-12-06'),
      needHours: 8,
      asOfIso: '2026-12-06',
    );
    final decayed =
        full.debtHours * 0.85 * 0.85; // missing night, then an 8 h night adds 0
    expect(r.debtHours, closeTo(decayed, 1e-9));
  });

  test('a manual night without times still counts for debt', () {
    final r = computeSleepDebt(
      _hours([6, 6], asOf, manual: true),
      needHours: 8,
      asOfIso: asOf,
    );
    expect(r.debtHours, closeTo(2 + 0.85 * 2, 1e-9));
  });

  test('the series covers the window, oldest first', () {
    final r = computeSleepDebt(
      _hours([7, 7, 7], asOf),
      needHours: 8,
      asOfIso: asOf,
    );
    expect(r.series, hasLength(14));
    expect(r.series.last.dateIso, asOf);
    expect(r.series.first.dateIso, '2026-11-25');
    expect(r.series.last.debtHours, r.debtHours);
  });

  test('nights after the viewed night are ignored', () {
    final r = computeSleepDebt(
      [
        ..._hours([8, 8], asOf),
        _slept('2026-12-09', 2),
      ],
      needHours: 8,
      asOfIso: asOf,
    );
    expect(r.debtHours, 0);
  });

  test('the week-ago figure is the same recursion seven nights earlier', () {
    // Short only in the last seven nights: no debt a week ago.
    final nights = _hours([8, 8, 8, 8, 8, 8, 8, 7, 7, 7, 7, 7, 7, 7], asOf);
    final r = computeSleepDebt(nights, needHours: 8, asOfIso: asOf);
    expect(r.debtHoursWeekAgo, 0);
    expect(r.debtHours, closeTo(4.53, 0.01));
  });

  test('free-day average is the mean of Saturday and Sunday nights', () {
    // 2026-12-05 Saturday, 2026-12-06 Sunday.
    final nights = [
      _slept('2026-12-05', 9),
      _slept('2026-12-06', 10),
      _slept('2026-12-07', 6),
    ];
    final r = computeSleepDebt(nights, needHours: 8, asOfIso: asOf);
    expect(r.freeDayAverageHours, closeTo(9.5, 1e-9));
  });

  test('free-day average needs two weekend nights', () {
    final r = computeSleepDebt(
      [_slept('2026-12-05', 9)],
      needHours: 8,
      asOfIso: asOf,
    );
    expect(r.freeDayAverageHours, isNull);
  });
}
