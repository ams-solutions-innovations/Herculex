import 'package:herculex/features/sleep/domain/intelligence/intelligence_params.dart';
import 'package:herculex/features/sleep/domain/intelligence/night_features.dart';
import 'package:herculex/features/sleep/domain/intelligence/robust_stats.dart';

enum DeviationStatus { calibrating, missing, normal, high, low }

/// How one metric of one night compares with the user's own normal.
class MetricDeviation {
  const MetricDeviation({
    required this.metric,
    required this.status,
    this.value,
    this.baseline,
    this.z,
    this.nightsUntilReady = 0,
    this.usualRange,
  });

  final SleepMetric metric;
  final DeviationStatus status;

  /// The night's value, in the metric's unit (ln-ms for HRV).
  final double? value;
  final RobustBaseline? baseline;
  final double? z;

  /// Earlier nights still needed before the metric is judged.
  final int nightsUntilReady;

  /// The user's usual range, in the metric's unit.
  final ({double low, double high})? usualRange;

  bool get isOff =>
      status == DeviationStatus.high || status == DeviationStatus.low;
}

/// Which device (and method) a vitals value came from. Nights are only
/// compared when this matches (D17): a baseline never mixes two devices.
/// Null for metrics that do not depend on a device.
String? sourceKeyFor(NightFeatures n, SleepMetric m) {
  final v = n.vitals;
  switch (m) {
    case SleepMetric.totalSleep:
    case SleepMetric.awake:
      return null;
    case SleepMetric.sleepingHr:
    case SleepMetric.lowestHr:
      return v?.source ?? '';
    case SleepMetric.hrv:
      return '${v?.hrvSource ?? ''}|${v?.hrvMethod?.name ?? ''}';
    case SleepMetric.respRate:
      return v?.respSource ?? '';
    case SleepMetric.spo2:
      return v?.spo2Source ?? '';
    case SleepMetric.temperature:
      return '${v?.tempSource ?? ''}|${v?.tempKind?.name ?? ''}';
  }
}

/// [night] against the user's own normal, one entry per [SleepMetric].
///
/// The history for a metric is the newest [SleepIntelligenceParams.baselineNights]
/// earlier nights that have a value from the same source. [excludeDates] are
/// nights to leave out of every baseline (tagged unwell or travel).
List<MetricDeviation> deviationsFor(
  NightFeatures night,
  List<NightFeatures> earlier, {
  Set<String> excludeDates = const {},
}) {
  final candidates = [
    for (final n in earlier)
      if (n.dateIso.compareTo(night.dateIso) < 0 &&
          !excludeDates.contains(n.dateIso))
        n,
  ]..sort((a, b) => b.dateIso.compareTo(a.dateIso));

  return [for (final m in SleepMetric.values) _deviation(night, candidates, m)];
}

MetricDeviation _deviation(
  NightFeatures night,
  List<NightFeatures> newestFirst,
  SleepMetric m,
) {
  final value = night.valueOf(m);
  if (value == null) {
    return MetricDeviation(metric: m, status: DeviationStatus.missing);
  }

  final source = sourceKeyFor(night, m);
  final history = <double>[];
  for (final n in newestFirst) {
    if (history.length >= SleepIntelligenceParams.baselineNights) break;
    final v = n.valueOf(m);
    if (v != null && sourceKeyFor(n, m) == source) history.add(v);
  }

  if (history.length < SleepIntelligenceParams.minBaselineNights) {
    return MetricDeviation(
      metric: m,
      status: DeviationStatus.calibrating,
      value: value,
      nightsUntilReady:
          SleepIntelligenceParams.minBaselineNights - history.length,
    );
  }

  final floor = SleepIntelligenceParams.madFloors[m]!;
  final baseline = RobustBaseline.of(history);
  final z = baseline.z(value, madFloor: floor);
  final status = z >= SleepIntelligenceParams.deviationZ
      ? DeviationStatus.high
      : z <= -SleepIntelligenceParams.deviationZ
      ? DeviationStatus.low
      : DeviationStatus.normal;
  return MetricDeviation(
    metric: m,
    status: status,
    value: value,
    baseline: baseline,
    z: z,
    usualRange: baseline.usualRange(madFloor: floor),
  );
}
