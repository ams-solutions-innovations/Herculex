import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/sleep/domain/intelligence/intelligence_params.dart';
import 'package:herculex/features/sleep/domain/intelligence/robust_stats.dart';

void main() {
  group('median, mad and percentile', () {
    test('median of odd and even lists', () {
      expect(median([3, 1, 2]), 2);
      expect(median([1, 2, 3, 4]), 2.5);
      expect(median([5]), 5);
    });

    test('median does not reorder the input', () {
      final values = [3.0, 1.0, 2.0];
      median(values);
      expect(values, [3.0, 1.0, 2.0]);
    });

    test('mad is unscaled and ignores a wild outlier', () {
      expect(mad([1, 2, 3, 4, 100]), 1.0);
    });

    test('percentile interpolates linearly', () {
      expect(percentile([1, 2, 3, 4, 5], 0), 1);
      expect(percentile([1, 2, 3, 4, 5], 1), 5);
      expect(percentile([1, 2, 3, 4, 5], 0.5), 3);
      expect(percentile([1, 2, 3, 4], 0.25), closeTo(1.75, 1e-9));
      expect(percentile([1, 2, 3, 4], 0.75), closeTo(3.25, 1e-9));
    });

    test('all three refuse an empty list', () {
      expect(() => median(const []), throwsArgumentError);
      expect(() => mad(const []), throwsArgumentError);
      expect(() => percentile(const [], 0.5), throwsArgumentError);
    });

    test('percentile refuses a p outside 0..1', () {
      expect(() => percentile([1, 2], -0.1), throwsArgumentError);
      expect(() => percentile([1, 2], 1.1), throwsArgumentError);
    });
  });

  group('RobustBaseline', () {
    test('z follows the spec formula', () {
      final b = RobustBaseline.of([50, 51, 52, 53, 54]);
      expect(b.median, 52);
      expect(b.mad, 1);
      expect(b.n, 5);
      expect(b.z(56, madFloor: 1.0), closeTo(2.698, 0.001));
      expect(b.z(48, madFloor: 1.0), closeTo(-2.698, 0.001));
    });

    test('a flat history uses the floor, not a division by zero', () {
      final b = RobustBaseline.of([50, 50, 50]);
      expect(b.z(51, madFloor: 1.0), closeTo(0.6745, 1e-4));
    });

    test('the usual range is median ± 1.5 scaled spreads', () {
      final b = RobustBaseline.of([50, 51, 52, 53, 54]);
      final r = b.usualRange(madFloor: 1.0);
      expect(r.low, closeTo(52 - 1.5 / 0.6745, 1e-6));
      expect(r.high, closeTo(52 + 1.5 / 0.6745, 1e-6));
    });

    test('the floor widens a too-narrow range', () {
      final b = RobustBaseline.of([50, 50, 50]);
      final r = b.usualRange(madFloor: 2.0);
      expect(r.high - r.low, closeTo(2 * 1.5 * 2.0 / 0.6745, 1e-6));
    });

    test('an empty history is refused', () {
      expect(() => RobustBaseline.of(const []), throwsArgumentError);
    });
  });

  group('parameters', () {
    test('every metric has a floor', () {
      for (final m in SleepMetric.values) {
        expect(SleepIntelligenceParams.madFloors[m], isNotNull, reason: '$m');
        expect(SleepIntelligenceParams.madFloors[m], greaterThan(0));
      }
    });

    test('the windows are consistent', () {
      expect(
        SleepIntelligenceParams.minBaselineNights,
        lessThanOrEqualTo(SleepIntelligenceParams.baselineNights),
      );
      expect(
        SleepIntelligenceParams.hrvMinRollingNights,
        lessThanOrEqualTo(SleepIntelligenceParams.hrvRollingNights),
      );
      expect(SleepIntelligenceParams.debtDecay, inExclusiveRange(0, 1));
    });
  });
}
