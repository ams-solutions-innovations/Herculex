// A night's heart rate as a series, for naming the beat under a moment. Pure
// Dart.

import 'package:herculex/features/health/domain/night_biometrics.dart';

/// The heart-rate readings of one night, in time order.
class NightHeartSeries {
  const NightHeartSeries(this.readings);

  /// Readings of one source between bedtime and wake-up.
  factory NightHeartSeries.from(
    Iterable<BiometricSample> samples, {
    required DateTime from,
    required DateTime to,
  }) => NightHeartSeries([
    for (final s in nightHeartRateReadings(samples, from: from, to: to))
      (at: s.from, bpm: s.value),
  ]);

  final List<({DateTime at, double bpm})> readings;

  /// A watch writes a reading every few minutes in sleep. One further than
  /// this from a moment says nothing about it (heuristic).
  static const reach = Duration(minutes: 10);

  bool get isEmpty => readings.isEmpty;

  /// The reading nearest [at], rounded, or null when none is within [reach].
  int? bpmAt(DateTime at) {
    ({DateTime at, double bpm})? nearest;
    var gap = reach + const Duration(microseconds: 1);
    for (final r in readings) {
      final d = r.at.difference(at).abs();
      if (d < gap) {
        gap = d;
        nearest = r;
      }
    }
    return nearest?.bpm.round();
  }
}
