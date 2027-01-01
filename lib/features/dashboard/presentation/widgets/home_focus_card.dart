import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/hx_card.dart';
import 'package:herculex/design_system/components/hx_doodle.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

/// The main action on Simplified Home. Each theme uses its own surface and
/// the accent identifies the area that needs attention.
class HomeFocusCard extends StatelessWidget {
  const HomeFocusCard({
    super.key,
    required this.label,
    required this.title,
    required this.description,
    required this.accent,
    required this.icon,
    required this.doodle,
    required this.actions,
  });

  final String label;
  final String title;
  final String description;
  final Color accent;
  final IconData icon;
  final HxDoodleId doodle;
  final Widget actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final look = context.hxLook;
    final hx = context.hx;
    final outlined = look.outlinedCards;
    final base = outlined
        ? hx.surfaceContainer
        : look.frostedCards
        ? HxBlocks.frostDay.heroText
        // fixed-colour: Sage's forest green, dark in both modes
        : const Color(0xFF193E30);
    // fixed-colour: text on the card's own dark ground
    final ink = outlined ? hx.onSurface : Colors.white;
    final actionFill = outlined
        ? hx.primary
        : look.frostedCards
        ? accent
        : HxBlocks.day.food;
    final actionInk = outlined
        ? hx.onPrimary
        : actionFill.computeLuminance() >= 0.18
        // fixed-colour: picked by how light the button is
        ? Colors.black
        // fixed-colour: picked by how light the button is
        : Colors.white;
    final edge = Color.alphaBlend(accent.withValues(alpha: 0.20), base);
    final radius = look.cardRadius;
    final actionStyle = FilledButton.styleFrom(
      backgroundColor: actionFill,
      foregroundColor: actionInk,
      minimumSize: const Size(0, 48),
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Stack(
        children: [
          HxCard(
            radius: radius,
            fill: base,
            gradient: look.frostedCards
                ? LinearGradient(
                    begin: Alignment.bottomLeft,
                    end: Alignment.topRight,
                    colors: [base, edge],
                  )
                : null,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            label,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: ink,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: HxSpace.x2),
                          Text(
                            title,
                            style: theme.textTheme.headlineSmall?.copyWith(
                              color: ink,
                              fontWeight: FontWeight.w800,
                              height: 1.08,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: HxSpace.x3),
                    if (look.showsDoodles)
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: HxBlocks.day.food,
                          shape: BoxShape.circle,
                        ),
                        child: HxDoodle(doodle, size: 60, onBrightFill: true),
                      )
                    else
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: Color.alphaBlend(
                            accent.withValues(alpha: 0.18),
                            edge,
                          ),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: accent.withValues(alpha: 0.50),
                          ),
                        ),
                        child: Icon(icon, size: 23, color: ink),
                      ),
                  ],
                ),
                if (description.isNotEmpty) ...[
                  const SizedBox(height: HxSpace.x2),
                  Text(
                    description,
                    style: theme.textTheme.bodyMedium?.copyWith(color: ink),
                  ),
                ],
                const SizedBox(height: HxSpace.x4),
                Theme(
                  data: theme.copyWith(
                    filledButtonTheme: FilledButtonThemeData(
                      style:
                          theme.filledButtonTheme.style?.merge(actionStyle) ??
                          actionStyle,
                    ),
                  ),
                  child: actions,
                ),
              ],
            ),
          ),
          if (look.frostedCards)
            Positioned(
              top: -56,
              right: -40,
              child: IgnorePointer(
                child: Container(
                  width: 168,
                  height: 168,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: accent.withValues(alpha: 0.14),
                      width: 9,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
