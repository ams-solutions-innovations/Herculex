import 'dart:math' as math;

import 'package:herculex/features/health/domain/night_biometrics.dart';
import 'package:herculex/features/sleep/domain/intelligence/intelligence_params.dart';
import 'package:herculex/features/sleep/domain/intelligence/iso_day.dart';
import 'package:herculex/features/sleep/domain/intelligence/night_features.dart';
import 'package:herculex/features/sleep/domain/intelligence/robust_stats.dart';

enum HrvTrendStatus {
  insufficient,
  withinRange,
  aboveRange,
  belowRange,
  belowRangeNarrowing,
  belowRangeUnstable,
}

/// The 7-night HRV average against the user's own band (after Plews et al.).
class HrvTrend {
  const HrvTrend({
    required this.status,
    required this.series,
    this.rollingMs,
    this.bandLowMs,
    this.bandHighMs,
    this.cv7,
    this.baselineCv,
    this.method,
  });

  final HrvTrendStatus status;

  /// The 7-night average, as a geometric mean in ms.
  final double? rollingMs;
  final double? bandLowMs;
  final double? bandHighMs;

  /// Spread of the last seven nights (SD / mean of ln-HRV) and the user's
  /// usual spread, for the "unusually steady" and "swinging" readings.
  final double? cv7;
  final double? baselineCv;
  final HrvMethod? method;

  /// The 7-night average ending each of the last 30 nights, for the chart.
  final List<({String dateIso, double? rollingMs})> series;
}

const int _seriesNights = 30;

double _mean(List<double> v) => v.reduce((a, b) => a + b) / v.length;

double _sd(List<double> v) {
  final m = _mean(v);
  final ss = v.fold(0.0, (s, x) => s + (x - m) * (x - m));
  return math.sqrt(ss / (v.length - 1));
}

/// Only nights with HRV from the newest night's device and method count: a
/// new device restarts the trend, never blends with the old one (D17).
HrvTrend computeHrvTrend(
  List<NightFeatures> nights, {
  required String asOfIso,
}) {
  final usable = [
    for (final n in nights)
      if (!n.isManual && n.lnHrv != null && n.dateIso.compareTo(asOfIso) <= 0)
        n,
  ]..sort((a, b) => a.dateIso.compareTo(b.dateIso));

  List<({String dateIso, double? rollingMs})> emptySeries() => [
    for (var i = _seriesNights - 1; i >= 0; i--)
      (dateIso: addIsoDays(asOfIso, -i), rollingMs: null),
  ];

  if (usable.isEmpty) {
    return HrvTrend(status: HrvTrendStatus.insufficient, series: emptySeries());
  }

  final newest = usable.last;
  final source = newest.vitals?.hrvSource;
  final method = newest.vitals?.hrvMethod;
  final ln = {
    for (final n in usable)
      if (n.vitals?.hrvSource == source && n.vitals?.hrvMethod == method)
        n.dateIso: n.lnHrv!,
  };

  /// The ln-HRV of the [days] calendar nights ending [endIso] that have one.
  List<double> window(String endIso, int days) => [
    for (var i = days - 1; i >= 0; i--)
      if (ln[addIsoDays(endIso, -i)] != null) ln[addIsoDays(endIso, -i)]!,
  ];

  const rollingN = SleepIntelligenceParams.hrvRollingNights;
  const minRolling = SleepIntelligenceParams.hrvMinRollingNights;

  double? rollingMsAt(String endIso) {
    final w = window(endIso, rollingN);
    return w.length < minRolling ? null : math.exp(_mean(w));
  }

  final series = [
    for (var i = _seriesNights - 1; i >= 0; i--)
      (
        dateIso: addIsoDays(asOfIso, -i),
        rollingMs: rollingMsAt(addIsoDays(asOfIso, -i)),
      ),
  ];

  final rolling = window(asOfIso, rollingN);
  if (rolling.length < minRolling) {
    return HrvTrend(
      status: HrvTrendStatus.insufficient,
      method: method,
      series: series,
    );
  }
  final rollingLn = _mean(rolling);
  final rollingMs = math.exp(rollingLn);

  final beforeEnd = addIsoDays(asOfIso, -rollingN);
  final baseline = window(beforeEnd, SleepIntelligenceParams.hrvBaselineNights);
  if (baseline.length < SleepIntelligenceParams.hrvMinBaselineNights) {
    return HrvTrend(
      status: HrvTrendStatus.insufficient,
      rollingMs: rollingMs,
      method: method,
      series: series,
    );
  }

  final mean = _mean(baseline);
  final half = SleepIntelligenceParams.hrvBandSd * _sd(baseline);
  final low = mean - half;
  final high = mean + half;

  double cvOf(List<double> v) => _sd(v) / _mean(v);
  final cv7 = cvOf(rolling);
  final slidingCvs = <double>[];
  for (
    var i = SleepIntelligenceParams.hrvBaselineNights - rollingN;
    i >= 0;
    i--
  ) {
    final w = window(addIsoDays(beforeEnd, -i), rollingN);
    if (w.length >= minRolling) slidingCvs.add(cvOf(w));
  }
  final baselineCv = slidingCvs.isEmpty ? null : median(slidingCvs);

  final HrvTrendStatus status;
  if (rollingLn > high) {
    status = HrvTrendStatus.aboveRange;
  } else if (rollingLn >= low) {
    status = HrvTrendStatus.withinRange;
  } else if (baselineCv != null &&
      cv7 < SleepIntelligenceParams.cvNarrowRatio * baselineCv) {
    status = HrvTrendStatus.belowRangeNarrowing;
  } else if (baselineCv != null &&
      cv7 > SleepIntelligenceParams.cvUnstableRatio * baselineCv) {
    status = HrvTrendStatus.belowRangeUnstable;
  } else {
    status = HrvTrendStatus.belowRange;
  }

  return HrvTrend(
    status: status,
    rollingMs: rollingMs,
    bandLowMs: math.exp(low),
    bandHighMs: math.exp(high),
    cv7: cv7,
    baselineCv: baselineCv,
    method: method,
    series: series,
  );
}
