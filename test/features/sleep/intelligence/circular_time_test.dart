import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/sleep/domain/intelligence/circular_time.dart';

void main() {
  test('minuteOfDay reads the wall clock', () {
    expect(minuteOfDay(DateTime(2026, 12, 8, 23, 30)), 1410);
    expect(minuteOfDay(DateTime(2026, 12, 8)), 0);
  });

  group('circularMeanMinutes', () {
    test('wraps across midnight', () {
      expect(
        circularMeanMinutes([1430, 10]),
        anyOf(closeTo(0, 0.5), closeTo(1440, 0.5)),
      );
    });

    test('is the plain value for one time', () {
      expect(circularMeanMinutes([600]), closeTo(600, 1e-6));
    });

    test('stays inside [0, 1440)', () {
      for (final v in [
        [1439, 1439],
        [1430, 20],
        [0, 0],
        [720, 721],
      ]) {
        final m = circularMeanMinutes(v);
        expect(m, greaterThanOrEqualTo(0));
        expect(m, lessThan(1440));
      }
    });

    test('a late-night cluster averages to late night, not midday', () {
      // 23:00, 23:30, 00:30: the plain average (≈ 1010 = 16:50) is wrong.
      final m = circularMeanMinutes([1380, 1410, 30]);
      expect(circularDiffMinutes(m.round(), 1410), inInclusiveRange(-30, 30));
    });

    test('refuses an empty list', () {
      expect(() => circularMeanMinutes(const []), throwsArgumentError);
    });
  });

  group('circularDiffMinutes', () {
    test('is signed and short way round', () {
      expect(circularDiffMinutes(10, 1430), 20);
      expect(circularDiffMinutes(1430, 10), -20);
      expect(circularDiffMinutes(600, 600), 0);
    });

    test('stays in [-720, 720)', () {
      expect(circularDiffMinutes(0, 720), -720);
      expect(circularDiffMinutes(720, 0), -720);
      expect(circularDiffMinutes(719, 0), 719);
    });
  });

  group('circularSdMinutes', () {
    test('identical times have no spread', () {
      expect(circularSdMinutes([600, 600, 600]), closeTo(0, 1e-6));
    });

    test('two times 120 minutes apart across midnight', () {
      expect(circularSdMinutes([1380, 60]), closeTo(60, 3));
    });

    test('a single time has no spread', () {
      expect(circularSdMinutes([300]), 0);
    });

    test('refuses an empty list', () {
      expect(() => circularSdMinutes(const []), throwsArgumentError);
    });
  });

  group('midpointMinuteOfDay', () {
    test('a day sleep from 08:00 to 15:00 has its midpoint at 11:30', () {
      expect(
        midpointMinuteOfDay(
          DateTime(2026, 12, 8, 8),
          DateTime(2026, 12, 8, 15),
        ),
        11 * 60 + 30,
      );
    });

    test('a night from 23:00 to 07:00 has its midpoint at 03:00', () {
      expect(
        midpointMinuteOfDay(
          DateTime(2026, 12, 7, 23),
          DateTime(2026, 12, 8, 7),
        ),
        3 * 60,
      );
    });

    test('an end that is not after the start gives the start', () {
      final t = DateTime(2026, 12, 8, 9, 15);
      expect(midpointMinuteOfDay(t, t), 9 * 60 + 15);
    });
  });
}
