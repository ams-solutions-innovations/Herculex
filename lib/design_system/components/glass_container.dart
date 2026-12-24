import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/hx_glass.dart';
import 'package:herculex/design_system/components/hx_tint.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

/// Frosted surface used across the dashboard, health and programs cards.
///
/// Now a thin adapter over [HxGlass] so the blur, fill and border come from
/// the token palette instead of the hardcoded hex fallbacks this widget used
/// to carry (which never matched light mode).
class GlassContainer extends StatelessWidget {
  final Widget child;
  final double borderRadius;
  final EdgeInsets padding;
  final double blur;

  /// Legacy sentinel: [Colors.white10] means "use the themed fill".
  final Color color;
  final Border? border;

  const GlassContainer({
    super.key,
    required this.child,
    this.borderRadius = HxRadius.xl,
    this.padding = const EdgeInsets.all(HxSpace.x4),
    this.blur = 15.0,
    this.color = Colors.white10, // fixed-colour: unset sentinel
    this.border,
  });

  @override
  Widget build(BuildContext context) {
    // Inside an HxTint a card with no colour of its own takes the tile's.
    // fixed-colour: unset sentinel
    final tint = color == Colors.white10 ? HxTint.fillOf(context) : null;
    return HxGlass(
      borderRadius: BorderRadius.circular(borderRadius),
      padding: padding,
      blur: blur,
      // fixed-colour: unset sentinel
      fill: color == Colors.white10 ? tint : color,
      flat: tint != null,
      borderColor: border?.top.color,
      child: child,
    );
  }
}
