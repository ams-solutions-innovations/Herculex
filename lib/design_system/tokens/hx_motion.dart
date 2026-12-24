import 'package:flutter/widgets.dart';
import 'package:herculex/design_system/motion/hx_motion_scope.dart';

/// Animation durations and curves, so motion feels like one system rather
/// than per-screen guesses.
abstract final class HxMotion {
  /// State flips that must feel instant: chips, toggles, tap feedback.
  static const Duration fast = Duration(milliseconds: 120);

  /// The default: most fades, slides and color transitions.
  static const Duration base = Duration(milliseconds: 200);

  /// Elements entering or leaving the screen.
  static const Duration slow = Duration(milliseconds: 300);

  /// Large surfaces: sheets, the quick-add menu, page-level reveals.
  static const Duration slower = Duration(milliseconds: 450);

  /// Decelerating curve for entrances — the workhorse.
  static const Curve emphasized = Curves.easeOutCubic;

  /// Slight overshoot for playful reveals (quick-add items, the "+" rotation).
  static const Curve emphasizedOvershoot = Curves.easeOutBack;

  /// Symmetric curve for state changes that stay on screen.
  static const Curve standard = Curves.easeInOut;

  /// Stagger between siblings in a sequenced reveal.
  static const Duration stagger = Duration(milliseconds: 40);

  /// Whether the phone, or the user's Calm motion switch, asks for no motion.
  /// Android's "Remove animations" sets `disableAnimations`; iOS Reduce Motion
  /// only sets `reduceMotion`, which `MediaQuery` does not carry, so both are
  /// asked.
  static bool isReduced(BuildContext context) =>
      HxMotionScope.calmOf(context) ||
      MediaQuery.disableAnimationsOf(context) ||
      View.of(context).platformDispatcher.accessibilityFeatures.reduceMotion;

  /// [duration], or none at all when the phone asks for no motion, for the
  /// implicit animations that take a duration.
  static Duration scaled(BuildContext context, Duration duration) =>
      isReduced(context) ? Duration.zero : duration;
}
