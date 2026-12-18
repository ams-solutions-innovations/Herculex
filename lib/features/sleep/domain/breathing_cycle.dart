import 'dart:math' as math;

/// Which half of the breath the guide is in.
enum BreathPhase { inhale, exhale }

/// One slow breath for the wind-down screen: in for 4 seconds, out for 6.
/// Plain maths on elapsed time, so the loop on screen and its tests read the
/// same numbers.
abstract final class BreathingCycle {
  static const inhale = Duration(seconds: 4);
  static const exhale = Duration(seconds: 6);
  static const length = Duration(seconds: 10);

  /// Where in the breath [elapsed] falls. Time past one breath wraps round.
  static Duration _within(Duration elapsed) =>
      Duration(microseconds: elapsed.inMicroseconds % length.inMicroseconds);

  static BreathPhase phaseAt(Duration elapsed) =>
      _within(elapsed) < inhale ? BreathPhase.inhale : BreathPhase.exhale;

  /// How full the lungs are, 0 (empty) to 1 (full). It eases in and out of
  /// each turn so the circle never lurches at the top or the bottom.
  static double fullnessAt(Duration elapsed) {
    final at = _within(elapsed);
    if (at < inhale) {
      return _ease(at.inMicroseconds / inhale.inMicroseconds);
    }
    final out = (at - inhale).inMicroseconds / exhale.inMicroseconds;
    return 1 - _ease(out);
  }

  /// A cosine ease: 0 → 1 with zero slope at both ends.
  static double _ease(double t) => 0.5 - 0.5 * math.cos(math.pi * t);
}
