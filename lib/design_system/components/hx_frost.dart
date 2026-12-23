import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

/// The blur behind a sheet or bar that paints its own frosted fill.
///
/// In a design without glass there is no blur, so the fill must be opaque:
/// colour it with [fill], or the screen behind shows through sharp.
class HxFrost extends StatelessWidget {
  const HxFrost({super.key, required this.sigma, required this.child});

  final double sigma;
  final Widget child;

  /// [color] at [alpha] over a blur; [color] as it is without one.
  static Color fill(
    BuildContext context,
    Color color, {
    required double alpha,
  }) => context.hxLook.useGlass ? color.withValues(alpha: alpha) : color;

  @override
  Widget build(BuildContext context) {
    if (!context.hxLook.useGlass) return child;
    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
      child: child,
    );
  }
}
