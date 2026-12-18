// A night's heart rate as a series, and the beat under a moment.

import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/health/domain/night_biometrics.dart';
import 'package:herculex/features/sleep/domain/night_heart_series.dart';

final _bed = DateTime(2026, 12, 8, 23);
final _wake = DateTime(2026, 12, 9, 7);

BiometricSample _hr(int minute, double bpm, {String source = 'watch'}) => (
  from: _bed.add(Duration(minutes: minute)),
  to: _bed.add(Duration(minutes: minute)),
  kind: BiometricKind.heartRate,
  value: bpm,
  source: source,
);

void main() {
  group('NightHeartSeries', () {
    test('names the reading nearest a moment, rounded', () {
      final series = NightHeartSeries.from(
        [_hr(0, 60), _hr(30, 48.4), _hr(60, 52)],
        from: _bed,
        to: _wake,
      );
      expect(series.bpmAt(_bed.add(const Duration(minutes: 28))), 48);
      expect(series.bpmAt(_bed.add(const Duration(minutes: 58))), 52);
    });

    test('says nothing when no reading is within ten minutes', () {
      final series = NightHeartSeries.from([_hr(0, 60)], from: _bed, to: _wake);
      expect(series.bpmAt(_bed.add(const Duration(minutes: 10))), 60);
      expect(series.bpmAt(_bed.add(const Duration(minutes: 11))), isNull);
    });

    test(
      'ignores readings outside the night, other kinds and sensor faults',
      () {
        final series = NightHeartSeries.from(
          [
            _hr(-30, 90),
            _hr(30, 0),
            _hr(60, 50),
            (
              from: _bed.add(const Duration(minutes: 90)),
              to: _bed.add(const Duration(minutes: 90)),
              kind: BiometricKind.hrvRmssd,
              value: 40,
              source: 'watch',
            ),
          ],
          from: _bed,
          to: _wake,
        );
        expect(series.readings, hasLength(1));
        expect(series.bpmAt(_bed.add(const Duration(minutes: 60))), 50);
      },
    );

    test('keeps the one source with the most readings', () {
      final series = NightHeartSeries.from(
        [_hr(0, 50), _hr(30, 51), _hr(60, 52, source: 'phone')],
        from: _bed,
        to: _wake,
      );
      expect(series.readings, hasLength(2));
    });

    test('an empty night names no beat', () {
      final series = NightHeartSeries.from(const [], from: _bed, to: _wake);
      expect(series.isEmpty, isTrue);
      expect(series.bpmAt(_bed), isNull);
    });
  });
}
