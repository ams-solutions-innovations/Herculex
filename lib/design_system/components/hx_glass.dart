import 'dart:ui';

import 'package:flutter/material.dart';

import 'package:herculex/design_system/tokens/tokens.dart';

/// Frosted-glass surface: a real backdrop blur behind a translucent fill with
/// a hairline border.
///
/// Deliberately has no colored shadow or bloom. Glass reads as *frosted*, not
/// *glowing* — depth comes from the blur and the border, never from emitted
/// light. Any elevation shadow must stay neutral and soft.
class HxGlass extends StatelessWidget {
  const HxGlass({
    super.key,
    required this.child,
    this.borderRadius,
    this.padding = const EdgeInsets.all(HxSpace.x4),
    this.blur = 16,
    this.fill,
    this.borderColor,
    this.shape = BoxShape.rectangle,
    this.flat = false,
  });

  final Widget child;

  /// Ignored when [shape] is [BoxShape.circle]. Defaults to [HxRadius.xl].
  final BorderRadius? borderRadius;
  final EdgeInsets padding;
  final double blur;

  /// Overrides the themed translucent fill.
  final Color? fill;
  final Color? borderColor;
  final BoxShape shape;

  /// A tile lies flat: no shadow under the paper card.
  final bool flat;

  /// Light neutral-tinted fill that lets the blur show through, matching the
  /// quick-add button's translucency. Used by the nav bar and back button.
  static Color frostedFill(HxColors hx) =>
      hx.onSurface.withValues(alpha: hx.isDark ? 0.10 : 0.06);

  static Color frostedBorder(HxColors hx) =>
      hx.onSurface.withValues(alpha: hx.isDark ? 0.22 : 0.16);

  /// The Sage card shadow: ink-tinted and soft, never coloured.
  static const BoxShadow paperShadow = BoxShadow(
    color: Color(0x1A1C2B22), // fixed-colour: shadow
    blurRadius: 20,
    offset: Offset(0, 8),
    spreadRadius: -14,
  );

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final look = context.hxLook;
    final isCircle = shape == BoxShape.circle;
    if (!look.useGlass) {
      return _paper(
        hx,
        borderRadius ?? BorderRadius.circular(look.cardRadius),
        outlined: look.outlinedCards,
        frosted: look.frostedCards,
      );
    }
    final radius = borderRadius ?? HxRadius.xlAll;

    // Dark glass sits slightly more opaque so blurred content behind it does
    // not muddy the foreground text.
    final resolvedFill =
        fill ?? hx.glassFill.withValues(alpha: hx.isDark ? 0.72 : 0.78);
    final resolvedBorder =
        borderColor ?? hx.glassBorder.withValues(alpha: hx.isDark ? 0.5 : 0.9);

    return ClipPath(
      clipper: ShapeBorderClipper(
        shape: isCircle
            ? const CircleBorder()
            : RoundedRectangleBorder(borderRadius: radius),
      ),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: resolvedFill,
            shape: shape,
            borderRadius: isCircle ? null : radius,
            border: Border.all(color: resolvedBorder, width: 1),
          ),
          child: child,
        ),
      ),
    );
  }

  /// Simplified designs: an opaque paper card, no blur and no clip.
  Widget _paper(
    HxColors hx,
    BorderRadius radius, {
    required bool outlined,
    required bool frosted,
  }) {
    final isCircle = shape == BoxShape.circle;
    return DecoratedBox(
      decoration: BoxDecoration(
        // A see-through fill meant for glass is laid onto the card colour,
        // so the paper stays opaque and the tint survives.
        color: switch (fill) {
          // Frost's glass stays see-through: that is the look.
          null => frosted ? hx.glassFill : hx.surfaceContainer,
          final f when frosted => f,
          final f when f.a < 1 => Color.alphaBlend(f, hx.surfaceContainer),
          final f => f,
        },
        shape: shape,
        borderRadius: isCircle ? null : radius,
        border: borderColor != null
            ? Border.all(color: borderColor!, width: 1)
            // Glass, tinted or not, keeps a light rim.
            : frosted
            ? Border.all(color: hx.glassBorder)
            // A tile keeps its tint; a plain card gets the line.
            : outlined && (fill == null || fill == hx.surfaceContainer)
            ? Border.all(color: hx.outlineVariant, width: 1.5)
            : null,
        boxShadow: flat || outlined || frosted ? null : const [paperShadow],
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}
