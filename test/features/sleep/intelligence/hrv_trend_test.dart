import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/health/domain/night_biometrics.dart';
import 'package:herculex/features/sleep/domain/intelligence/hrv_trend.dart';
import 'package:herculex/features/sleep/domain/intelligence/night_features.dart';

import 'fixtures.dart';

const _asOf = '2026-12-08';

/// 67 nights ending on [_asOf]: 60 of baseline, then the last 7 replaced by
/// [recent] (one HRV in ms per night, oldest first; null = night missing).
List<NightFeatures> _nights(List<double?> recent, {int baseline = 60}) {
  final all = syntheticNights(count: baseline + 7, endIso: _asOf, hrvMs: 60);
  final base = all.take(baseline).toList();
  final last = all.skip(baseline).toList();
  return [
    ...base,
    for (var i = 0; i < 7; i++)
      if (recent[i] != null) withHrv(last[i], ms: recent[i]),
  ];
}

void main() {
  test('needs 5 of the last 7 nights', () {
    final four = computeHrvTrend(
      _nights([60, 60, null, 60, null, 60, null]),
      asOfIso: _asOf,
    );
    expect(four.status, HrvTrendStatus.insufficient);
    final five = computeHrvTrend(
      _nights([60, 60, null, 60, null, 60, 60]),
      asOfIso: _asOf,
    );
    expect(five.status, isNot(HrvTrendStatus.insufficient));
  });

  test('needs 21 baseline nights', () {
    final recent = List<double?>.filled(7, 60);
    expect(
      computeHrvTrend(_nights(recent, baseline: 20), asOfIso: _asOf).status,
      HrvTrendStatus.insufficient,
    );
    expect(
      computeHrvTrend(_nights(recent, baseline: 21), asOfIso: _asOf).status,
      isNot(HrvTrendStatus.insufficient),
    );
  });

  test('a usual week is within range', () {
    final t = computeHrvTrend(_nights(List.filled(7, 60.0)), asOfIso: _asOf);
    expect(t.status, HrvTrendStatus.withinRange);
    expect(t.rollingMs, closeTo(60, 3));
    expect(t.bandLowMs, lessThan(t.rollingMs!));
    expect(t.bandHighMs, greaterThan(t.rollingMs!));
    expect(t.method, HrvMethod.sdnn);
  });

  test('a week above the band is aboveRange', () {
    final t = computeHrvTrend(_nights(List.filled(7, 95.0)), asOfIso: _asOf);
    expect(t.status, HrvTrendStatus.aboveRange);
    expect(t.rollingMs, closeTo(95, 1));
  });

  test('below the band with a narrower spread is belowRangeNarrowing', () {
    final t = computeHrvTrend(_nights(List.filled(7, 40.0)), asOfIso: _asOf);
    expect(t.status, HrvTrendStatus.belowRangeNarrowing);
    expect(t.cv7, lessThan(0.75 * t.baselineCv!));
  });

  test('below the band with a wider spread is belowRangeUnstable', () {
    final t = computeHrvTrend(
      _nights([30, 52, 30, 52, 30, 52, 30]),
      asOfIso: _asOf,
    );
    expect(t.status, HrvTrendStatus.belowRangeUnstable);
    expect(t.cv7, greaterThan(1.5 * t.baselineCv!));
  });

  test('below the band with an ordinary spread is plain belowRange', () {
    // Moves about as much as the baseline does.
    final base = syntheticNights(count: 67, endIso: _asOf, hrvMs: 60);
    final shifted = [
      for (var i = 0; i < base.length; i++)
        i < 60 ? base[i] : withHrv(base[i], ms: base[i].vitals!.hrvMs! * 0.7),
    ];
    final t = computeHrvTrend(shifted, asOfIso: _asOf);
    expect(t.status, HrvTrendStatus.belowRange);
  });

  test('a change of HRV source restarts the trend', () {
    final base = syntheticNights(count: 67, endIso: _asOf, hrvMs: 60);
    final switched = [
      for (var i = 0; i < base.length; i++)
        i < 60 ? base[i] : withHrv(base[i], source: 'ringB'),
    ];
    final t = computeHrvTrend(switched, asOfIso: _asOf);
    expect(t.status, HrvTrendStatus.insufficient);
  });

  test('sdnn and rmssd never share a baseline', () {
    final base = syntheticNights(count: 67, endIso: _asOf, hrvMs: 60);
    final switched = [
      for (var i = 0; i < base.length; i++)
        i < 60 ? base[i] : withHrv(base[i], method: HrvMethod.rmssd),
    ];
    final t = computeHrvTrend(switched, asOfIso: _asOf);
    expect(t.status, HrvTrendStatus.insufficient);
    expect(t.method, HrvMethod.rmssd);
  });

  test('manual nights and nights without HRV are not counted', () {
    final nights = _nights(List.filled(7, 60.0));
    final withManual = [
      ...nights.take(nights.length - 1),
      NightFeatures(
        dateIso: nights.last.dateIso,
        isManual: true,
        totalSleepMin: 400,
      ),
    ];
    final t = computeHrvTrend(withManual, asOfIso: _asOf);
    expect(t.status, isNot(HrvTrendStatus.insufficient)); // 6 of 7 remain
  });

  test('nights after the viewed night are ignored', () {
    final nights = _nights(List.filled(7, 60.0));
    final later = syntheticNights(count: 3, endIso: '2026-12-11', hrvMs: 200);
    final t = computeHrvTrend([...nights, ...later], asOfIso: _asOf);
    expect(t.status, HrvTrendStatus.withinRange);
  });

  test('the series covers the last 30 nights', () {
    final t = computeHrvTrend(_nights(List.filled(7, 60.0)), asOfIso: _asOf);
    expect(t.series, hasLength(30));
    expect(t.series.last.dateIso, _asOf);
    expect(t.series.last.rollingMs, closeTo(60, 3));
  });

  test('no HRV at all is insufficient with an empty trend', () {
    final t = computeHrvTrend(const [], asOfIso: _asOf);
    expect(t.status, HrvTrendStatus.insufficient);
    expect(t.rollingMs, isNull);
    expect(t.series, hasLength(30));
  });
}
