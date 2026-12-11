import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/sleep/domain/intelligence/night_features.dart';
import 'package:herculex/features/sleep/domain/intelligence/stage_baseline.dart';

import 'fixtures.dart';

NightFeatures _night(
  int dayOffset, {
  double? deepMin,
  double? remMin,
  bool isManual = false,
}) => NightFeatures(
  dateIso: isoOf(DateTime(2026, 11, 1 + dayOffset)),
  totalSleepMin: 450,
  isManual: isManual,
  deepMin: deepMin,
  remMin: remMin,
);

void main() {
  // 14 nights on 1-14 November; the night being judged is the 15th.
  final nights = [for (var i = 0; i < 14; i++) _night(i, deepMin: 80 + i % 3)];
  final before = isoOf(DateTime(2026, 11, 15));

  test('is the median and spread of the earlier nights', () {
    final b = stageBaseline(
      nights,
      beforeIso: before,
      minutesOf: (n) => n.deepMin,
    );
    expect(b, isNotNull);
    expect(b!.n, 14);
    expect(b.median, closeTo(81, 1));
  });

  test('is null below the minimum number of nights', () {
    expect(
      stageBaseline(
        nights.take(13).toList(),
        beforeIso: before,
        minutesOf: (n) => n.deepMin,
      ),
      isNull,
    );
  });

  test('ignores the night itself and later ones', () {
    final withSelf = [...nights, _night(14, deepMin: 10), _night(15)];
    final b = stageBaseline(
      withSelf,
      beforeIso: before,
      minutesOf: (n) => n.deepMin,
    );
    expect(b!.n, 14);
  });

  test('leaves out manual nights, missing values and excluded dates', () {
    final mixed = [
      ...nights,
      _night(-1, deepMin: 200, isManual: true),
      _night(-2),
    ];
    final b = stageBaseline(
      mixed,
      beforeIso: before,
      minutesOf: (n) => n.deepMin,
      excludeDates: {nights.first.dateIso},
    );
    expect(b, isNull); // 13 usable nights are left
  });

  test('uses only the newest baseline-sized window', () {
    final many = [
      for (var i = 0; i < 60; i++) _night(i - 40, deepMin: i < 30 ? 30 : 90),
    ];
    final b = stageBaseline(
      many,
      beforeIso: isoOf(DateTime(2026, 11, 21)),
      minutesOf: (n) => n.deepMin,
    );
    expect(b!.n, 28);
    expect(b.median, 90);
  });
}
