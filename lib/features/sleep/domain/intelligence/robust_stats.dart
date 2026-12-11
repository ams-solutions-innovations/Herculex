import 'dart:math' as math;

import 'package:herculex/features/sleep/domain/intelligence/intelligence_params.dart';

/// Turns a median absolute deviation into a standard-deviation-sized unit
/// (spec §4): `0.6745` is the normal distribution's 75th percentile.
const double robustZScale = 0.6745;

List<double> _sorted(List<double> v) {
  if (v.isEmpty) {
    throw ArgumentError.value(v, 'v', 'must not be empty');
  }
  return [...v]..sort();
}

/// The middle value; the mean of the two middle values for an even count.
double median(List<double> v) {
  final s = _sorted(v);
  final mid = s.length ~/ 2;
  return s.length.isOdd ? s[mid] : (s[mid - 1] + s[mid]) / 2;
}

/// Median absolute deviation from the median, unscaled.
double mad(List<double> v) {
  final m = median(v);
  return median([for (final x in v) (x - m).abs()]);
}

/// Linear interpolation between the closest ranks; [p] is in 0..1.
double percentile(List<double> v, double p) {
  if (p < 0 || p > 1) {
    throw ArgumentError.value(p, 'p', 'must be between 0 and 1');
  }
  final s = _sorted(v);
  final rank = p * (s.length - 1);
  final lo = rank.floor();
  final hi = rank.ceil();
  return s[lo] + (s[hi] - s[lo]) * (rank - lo);
}

/// A user's normal for one metric: the median, how much it usually moves
/// (MAD) and how many nights that is based on.
class RobustBaseline {
  const RobustBaseline({
    required this.median,
    required this.mad,
    required this.n,
  });

  factory RobustBaseline.of(List<double> values) => RobustBaseline(
    median: _medianOf(values),
    mad: _madOf(values),
    n: values.length,
  );

  final double median;
  final double mad;
  final int n;

  /// `0.6745 · (x − median) / max(MAD, floor)`; the floor stops a very steady
  /// history from turning a small wobble into a huge z.
  double z(double x, {required double madFloor}) =>
      robustZScale * (x - median) / math.max(mad, madFloor);

  /// The range shown as "your usual": `median ± deviationZ` scaled spreads.
  ({double low, double high}) usualRange({required double madFloor}) {
    final half =
        SleepIntelligenceParams.deviationZ *
        math.max(mad, madFloor) /
        robustZScale;
    return (low: median - half, high: median + half);
  }
}

// Inside RobustBaseline the `median` and `mad` fields shadow the functions.
double _medianOf(List<double> v) => median(v);
double _madOf(List<double> v) => mad(v);
