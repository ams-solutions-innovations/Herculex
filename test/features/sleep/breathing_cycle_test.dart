// The breath the wind-down circle follows: 4 seconds in, 7 held, 8 out, four
// times over, easing at both turns so the circle never lurches.

import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/sleep/domain/breathing_cycle.dart';

Duration _s(num seconds) => Duration(microseconds: (seconds * 1e6).round());

void main() {
  group('BreathingCycle', () {
    test('one breath is 4 in, 7 held and 8 out, four times', () {
      expect(BreathingCycle.inhale, _s(4));
      expect(BreathingCycle.hold, _s(7));
      expect(BreathingCycle.exhale, _s(8));
      expect(BreathingCycle.length, _s(19));
      expect(BreathingCycle.rounds, 4);
      expect(BreathingCycle.total, _s(76));
    });

    test('names the phase', () {
      expect(BreathingCycle.phaseAt(Duration.zero), BreathPhase.inhale);
      expect(BreathingCycle.phaseAt(_s(3.9)), BreathPhase.inhale);
      expect(BreathingCycle.phaseAt(_s(4)), BreathPhase.hold);
      expect(BreathingCycle.phaseAt(_s(10.9)), BreathPhase.hold);
      expect(BreathingCycle.phaseAt(_s(11)), BreathPhase.exhale);
      expect(BreathingCycle.phaseAt(_s(19)), BreathPhase.inhale);
    });

    test('counts each phase down to 1', () {
      expect(
        [
          BreathingCycle.secondsLeftAt(Duration.zero),
          BreathingCycle.secondsLeftAt(_s(4)),
          BreathingCycle.secondsLeftAt(_s(11)),
        ],
        [4, 7, 8],
      );
      expect(
        [for (var s = 0; s < 4; s++) BreathingCycle.secondsLeftAt(_s(s))],
        [4, 3, 2, 1],
      );
      expect(BreathingCycle.secondsLeftAt(_s(3.5)), 1);
    });

    test('names the round', () {
      expect(BreathingCycle.roundAt(Duration.zero), 1);
      expect(BreathingCycle.roundAt(_s(19)), 2);
      expect(BreathingCycle.roundAt(_s(75.9)), 4);
      expect(BreathingCycle.roundAt(_s(76)), 4);
    });

    test('empty at the start, full while held, empty at the end', () {
      expect(BreathingCycle.fullnessAt(Duration.zero), closeTo(0, 1e-9));
      expect(BreathingCycle.fullnessAt(_s(4)), closeTo(1, 1e-9));
      expect(BreathingCycle.fullnessAt(_s(8)), 1);
      expect(BreathingCycle.fullnessAt(_s(11)), closeTo(1, 1e-9));
      expect(BreathingCycle.fullnessAt(_s(19)), closeTo(0, 1e-9));
    });

    test('is halfway in the middle of the breath in and out', () {
      expect(BreathingCycle.fullnessAt(_s(2)), closeTo(0.5, 1e-9));
      expect(BreathingCycle.fullnessAt(_s(15)), closeTo(0.5, 1e-9));
    });

    test('rises through the in-breath and falls through the out-breath', () {
      double at(int tenths) => BreathingCycle.fullnessAt(_s(tenths / 10));
      for (var i = 0; i + 3 <= 40; i += 3) {
        expect(at(i + 3), greaterThan(at(i)));
      }
      for (var i = 110; i + 3 <= 190; i += 3) {
        expect(at(i + 3), lessThan(at(i)));
      }
    });

    test('eases at the turns: the circle barely moves just either side', () {
      double step(double s) =>
          (BreathingCycle.fullnessAt(_s(s + 0.05)) -
                  BreathingCycle.fullnessAt(_s(s)))
              .abs();
      expect(step(3.95), lessThan(step(1.95) / 5));
      expect(step(0), lessThan(step(1.95) / 5));
      expect(step(11), lessThan(step(14.95) / 5));
    });
  });
}
