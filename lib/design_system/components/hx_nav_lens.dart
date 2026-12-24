import 'dart:ui';

import 'package:flutter/material.dart';

/// Pure maths for the nav bar's drag-the-lens gesture, kept apart from the
/// widget so it can be tested without a finger.
///
/// Positions are in *slot units*: 0 is the centre of the first destination,
/// `count - 1` the centre of the last, and 0.5 sits between the first two.
abstract final class HxNavLensMath {
  /// The lens position under a finger at [dx], inside a track [width] wide
  /// that starts [inset] from the bar's left edge. Held to the first and
  /// last destination, so the lens never leaves the bar.
  static double slotAt(
    double dx, {
    required double width,
    required int count,
    double inset = 0,
  }) {
    final slot = (width - inset * 2) / count;
    if (slot <= 0) return 0;
    return ((dx - inset) / slot - 0.5).clamp(0.0, count - 1.0);
  }

  /// The destination a release lands on: the nearest slot to [position],
  /// pushed a little further the way a flick was heading.
  /// [velocity] is in slots per second.
  static int snap(double position, double velocity, int count) =>
      (position + velocity * 0.08).round().clamp(0, count - 1);

  /// How far the lens stretches along its travel at [velocity] (slots per
  /// second): a gentle rubber-band, never more than a third.
  static double stretchFor(double velocity) =>
      (velocity.abs() * 0.06).clamp(0.0, 0.33);
}

/// The nav bar's selection blob. At rest it is the plain filled circle; while
/// it is held ([grab] towards 1) it grows past the bar's edges into a glass
/// lens, like the one in iOS 26's tab bar, and [stretch] pulls it long in the
/// direction of travel.
///
/// Flat, with no coloured shadow or halo: glass reads as frosted, not glowing.
class HxNavLens extends StatelessWidget {
  const HxNavLens({
    super.key,
    required this.fill,
    this.grab = 0,
    this.stretch = 0,
    this.restSize = 44,
  });

  final Color fill;

  /// 0 at rest, 1 fully held.
  final double grab;

  /// 0 when still; positive while moving fast.
  final double stretch;

  /// Diameter of the resting circle.
  final double restSize;

  /// Width and height of the lens at its current [grab] and [stretch].
  Size get size =>
      Size((restSize + 24 * grab) * (1 + stretch), restSize + 20 * grab);

  @override
  Widget build(BuildContext context) {
    final s = size;
    final radius = BorderRadius.circular(s.height / 2);
    final glass = grab > 0.02;
    final blob = DecoratedBox(
      key: const ValueKey('hx-nav-bubble'),
      decoration: BoxDecoration(
        borderRadius: radius,
        // Clearer as it is held, so the icon underneath reads through.
        color: fill.withValues(alpha: 1 - 0.2 * grab),
        border: glass
            ? Border.all(
                // fixed-colour: glass highlight
                color: Colors.white.withValues(alpha: 0.5 * grab),
                width: 1.2,
              )
            : null,
        gradient: glass
            ? LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  // fixed-colour: glass highlight
                  Colors.white.withValues(alpha: 0.28 * grab),
                  // fixed-colour: glass highlight
                  Colors.white.withValues(alpha: 0),
                ],
              )
            : null,
      ),
      child: SizedBox(width: s.width, height: s.height),
    );
    if (!glass) return blob;
    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 2.5 * grab, sigmaY: 2.5 * grab),
        child: blob,
      ),
    );
  }
}
