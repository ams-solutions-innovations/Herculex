import 'dart:ui';

import 'package:herculex/design_system/tokens/tokens.dart';

/// The one colour scale for "how far towards a goal": the Food rings, the meal
/// bars and the Nutrient Overview all read it, so the same state is the same
/// colour everywhere.
///
/// Green while there is plenty of room, sliding to amber as you near the goal,
/// and red **only above it**. Reaching the goal exactly is not over.
abstract final class HxProgressScale {
  /// Up to here the colour is plain green.
  static const double greenUntil = 0.5;

  /// From here to the goal the colour is full amber.
  static const double amberFrom = 0.95;

  /// Whether [value] has gone past [goal]. Compares as given, so callers that
  /// show whole numbers pass whole numbers and never see "628 of 628" in red.
  static bool isOver(num value, num goal) => goal > 0 && value > goal;

  /// The colour for [ratio] (value ÷ goal): green → amber up to 1, red past it.
  static Color colorOfRatio(HxColors hx, double ratio) {
    if (ratio > 1) return hx.danger;
    if (ratio <= greenUntil) return hx.success;
    final t = ((ratio - greenUntil) / (amberFrom - greenUntil)).clamp(0.0, 1.0);
    if (!hx.blendsStatus) return t < 0.5 ? hx.success : hx.warning;
    return Color.lerp(hx.success, hx.warning, t)!;
  }

  /// [colorOfRatio] for an amount against its goal; neutral-green with no goal.
  static Color colorOf(HxColors hx, {required num value, required num? goal}) {
    if (goal == null || goal <= 0) return hx.success;
    if (isOver(value, goal)) return hx.danger;
    return colorOfRatio(hx, value / goal);
  }
}
