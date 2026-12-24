import 'dart:math' as math;

/// Which part of the breath the guide is in.
enum BreathPhase { inhale, hold, exhale }

/// The 4-7-8 breath for the wind-down screen: in for 4 seconds, held for 7,
/// out for 8, four times. Plain maths on elapsed time, so the guide on screen
/// and its tests read the same numbers.
abstract final class BreathingCycle {
  static const inhale = Duration(seconds: 4);
  static const hold = Duration(seconds: 7);
  static const exhale = Duration(seconds: 8);
  static const length = Duration(seconds: 19);
  static const rounds = 4;

  /// The whole sitting.
  static const total = Duration(seconds: 76);

  /// Where in the breath [elapsed] falls. Time past one breath wraps round.
  static Duration _within(Duration elapsed) =>
      Duration(microseconds: elapsed.inMicroseconds % length.inMicroseconds);

  static BreathPhase phaseAt(Duration elapsed) {
    final at = _within(elapsed);
    if (at < inhale) return BreathPhase.inhale;
    return at < inhale + hold ? BreathPhase.hold : BreathPhase.exhale;
  }

  /// The count of the current part, running down to 1.
  static int secondsLeftAt(Duration elapsed) {
    final at = _within(elapsed);
    final ends = switch (phaseAt(elapsed)) {
      BreathPhase.inhale => inhale,
      BreathPhase.hold => inhale + hold,
      BreathPhase.exhale => length,
    };
    return ((ends - at).inMicroseconds / Duration.microsecondsPerSecond).ceil();
  }

  /// Which round [elapsed] is in, 1 to [rounds].
  static int roundAt(Duration elapsed) =>
      math.min(rounds, elapsed.inMicroseconds ~/ length.inMicroseconds + 1);

  /// How full the lungs are, 0 (empty) to 1 (full). It eases in and out of
  /// each turn so the circle never lurches at the top or the bottom.
  static double fullnessAt(Duration elapsed) {
    final at = _within(elapsed);
    return switch (phaseAt(elapsed)) {
      BreathPhase.inhale => _ease(at.inMicroseconds / inhale.inMicroseconds),
      BreathPhase.hold => 1,
      BreathPhase.exhale =>
        1 - _ease((at - inhale - hold).inMicroseconds / exhale.inMicroseconds),
    };
  }

  /// A cosine ease: 0 → 1 with zero slope at both ends.
  static double _ease(double t) => 0.5 - 0.5 * math.cos(math.pi * t);
}
