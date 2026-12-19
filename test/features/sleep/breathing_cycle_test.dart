// The breath the wind-down circle follows: 4 seconds in, 6 out, easing at
// both turns so the circle never lurches.

import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/sleep/domain/breathing_cycle.dart';

Duration _s(double seconds) => Duration(microseconds: (seconds * 1e6).round());

void main() {
  group('BreathingCycle', () {
    test('one breath is 4 seconds in and 6 out', () {
      expect(BreathingCycle.inhale, const Duration(seconds: 4));
      expect(BreathingCycle.exhale, const Duration(seconds: 6));
      expect(
        BreathingCycle.length,
        BreathingCycle.inhale + BreathingCycle.exhale,
      );
    });

    test('starts empty, is full at the turn and empty again at the end', () {
      expect(BreathingCycle.fullnessAt(Duration.zero), closeTo(0, 1e-9));
      expect(BreathingCycle.fullnessAt(_s(4)), closeTo(1, 1e-9));
      expect(BreathingCycle.fullnessAt(_s(10)), closeTo(0, 1e-9));
    });

    test('is halfway in the middle of each half', () {
      expect(BreathingCycle.fullnessAt(_s(2)), closeTo(0.5, 1e-9));
      expect(BreathingCycle.fullnessAt(_s(7)), closeTo(0.5, 1e-9));
    });

    test('rises through the in-breath and falls through the out-breath', () {
      double at(double s) => BreathingCycle.fullnessAt(_s(s));
      // In tenths of a second, so no float error steps over the turn.
      for (var i = 0; i + 3 <= 40; i += 3) {
        expect(at((i + 3) / 10), greaterThan(at(i / 10)));
      }
      for (var i = 40; i + 3 <= 100; i += 3) {
        expect(at((i + 3) / 10), lessThan(at(i / 10)));
      }
    });

    test('eases at the turns: the circle barely moves just either side', () {
      double step(double s) =>
          (BreathingCycle.fullnessAt(_s(s + 0.05)) -
                  BreathingCycle.fullnessAt(_s(s)))
              .abs();
      expect(step(3.95), lessThan(step(1.95) / 5));
      expect(step(0), lessThan(step(1.95) / 5));
    });

    test('names the phase', () {
      expect(BreathingCycle.phaseAt(Duration.zero), BreathPhase.inhale);
      expect(BreathingCycle.phaseAt(_s(3.99)), BreathPhase.inhale);
      expect(BreathingCycle.phaseAt(_s(4)), BreathPhase.exhale);
      expect(BreathingCycle.phaseAt(_s(9.99)), BreathPhase.exhale);
    });

    test('time past one breath wraps round into the next', () {
      expect(BreathingCycle.phaseAt(_s(12)), BreathPhase.inhale);
      expect(BreathingCycle.phaseAt(_s(15)), BreathPhase.exhale);
      expect(
        BreathingCycle.fullnessAt(_s(32)),
        closeTo(BreathingCycle.fullnessAt(_s(2)), 1e-9),
      );
    });
  });
}
