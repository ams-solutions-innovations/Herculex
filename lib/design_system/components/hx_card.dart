import 'package:flutter/material.dart';

import 'package:herculex/design_system/theme/haptics.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

/// The app's standard card surface.
///
/// Promoted from the private `_card()` helper that lived inside
/// `dashboard_widgets.dart`, which meant every other feature re-implemented
/// the same container by hand.
class HxCard extends StatelessWidget {
  const HxCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(HxSpace.x5),
    this.radius,
    this.onTap,
    this.accent,
    this.fill,
    this.gradient,
    this.useAccentGradient = true,
  });

  final Widget child;
  final EdgeInsets padding;

  /// Defaults to [HxRadius.xl] — the pill-family corner the app is built on.
  final double? radius;
  final VoidCallback? onTap;

  /// Tints the border and lifts the fill slightly, used to color-code a card
  /// to its domain (nutrition, training, fasting, recovery).
  final Color? accent;
  final Color? fill;
  final Gradient? gradient;
  final bool useAccentGradient;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final borderRadius = BorderRadius.circular(radius ?? HxRadius.xl);
    final accent = this.accent;

    // Only a frosted design has sheens and tinted outlines.
    final glass = context.hxLook.useGlass;
    final look = context.hxLook;
    final cardGradient =
        gradient ??
        (accent != null && useAccentGradient && glass
            ? LinearGradient(
                colors: [
                  accent.withValues(alpha: hx.isDark ? 0.16 : 0.12),
                  hx.surfaceContainerLowest,
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              )
            : null);

    final card = Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        gradient: cardGradient,
        color: cardGradient == null
            ? (fill ??
                  // Ink's accent is black and Frost's is near it: a wash of
                  // either is just grey.
                  (accent == null ||
                          ((look.outlinedCards || look.frostedCards) &&
                              accent == hx.primary)
                      ? context.hxCardFill
                      : Color.alphaBlend(
                          accent.withValues(
                            alpha: _washAlpha(
                              hx.isDark,
                              sheen: useAccentGradient && !glass,
                            ),
                          ),
                          context.hxCardFill,
                        )))
            : null,
        borderRadius: borderRadius,
        border: look.outlinedCards
            ? Border.all(color: hx.outlineVariant, width: 1.5)
            : look.frostedCards
            ? Border.all(color: hx.glassBorder)
            : Border.all(
                color: accent != null && glass
                    ? accent.withValues(alpha: 0.3)
                    : hx.outlineVariant.withValues(alpha: 0.3),
              ),
      ),
      child: child,
    );

    if (onTap == null) return card;

    return InkWell(
      onTap: () {
        Haptics.selection();
        onTap!();
      },
      borderRadius: borderRadius,
      child: card,
    );
  }
}

/// How much of the accent a solid card takes: the strength of the sheen it
/// stands in for, or the faint wash of a card that never had one.
double _washAlpha(bool isDark, {required bool sheen}) =>
    sheen ? (isDark ? 0.16 : 0.12) : (isDark ? 0.06 : 0.04);
