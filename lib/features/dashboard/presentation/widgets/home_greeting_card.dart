import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/hx_card.dart';
import 'package:herculex/design_system/components/hx_living_doodle.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/dashboard/domain/home_greeting.dart';
import 'package:herculex/features/dashboard/presentation/widgets/home_scroll_depth.dart';

/// The Sage Home card: time of day, one drawing, one sentence, one number,
/// one action, on the yellow block. The block is bright at night too, so its
/// ink never follows the palette. Pure display; the dashboard connects data and routing.
class HomeGreetingCard extends StatelessWidget {
  const HomeGreetingCard({
    super.key,
    required this.greeting,
    required this.onAction,
    this.showGreeting = true,
  });

  final HomeGreeting greeting;
  final ValueChanged<HomeGreetingTarget> onAction;
  final bool showGreeting;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final blockInk = HxBlocks.of(
      context.hxLook.design,
      context.hx.brightness,
    ).heroText;
    final hx = context.hx;
    final ink = showGreeting ? blockInk : hx.onSurface;
    final big = MediaQuery.textScalerOf(context).scale(14) / 14 > 1.3;
    final chip = greeting.chip;

    return HxCard(
      fill: showGreeting ? context.hxBlock(HxBlock.hero) : context.hxCardFill,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (context.hxLook.showsDoodles) ...[
                // The drawing lifts and tips as Home scrolls past it.
                HomeDepth(
                  builder: (context, depth, child) => Transform.translate(
                    offset: Offset(0, depth.drawingDy),
                    child: Transform.rotate(
                      angle: depth.drawingDegrees * math.pi / 180,
                      child: Transform.scale(
                        scale: depth.drawingScale,
                        child: child,
                      ),
                    ),
                  ),
                  child: HxLivingDoodle(
                    greeting.doodle,
                    key: const ValueKey('home-greeting-drawing'),
                    size: !showGreeting || big ? 72 : 96,
                    onBrightFill: showGreeting,
                  ),
                ),
                const SizedBox(width: HxSpace.x4),
              ],
              Expanded(
                child: HomeDepth(
                  builder: (context, depth, child) => Opacity(
                    key: const ValueKey('home-greeting-copy'),
                    opacity: depth.greetingOpacity,
                    child: child,
                  ),
                  child: Semantics(
                    container: true,
                    label: showGreeting
                        ? '${greeting.headline} ${greeting.sentence}'
                        : greeting.sentence,
                    child: ExcludeSemantics(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (showGreeting) ...[
                            Text(
                              greeting.kicker,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: ink,
                                letterSpacing: 0.8,
                              ),
                            ),
                            const SizedBox(height: HxSpace.x1),
                            Text(
                              greeting.headline,
                              style: theme.textTheme.titleLarge?.copyWith(
                                color: ink,
                              ),
                            ),
                            const SizedBox(height: HxSpace.x1),
                          ],
                          Text(
                            greeting.sentence,
                            style:
                                (showGreeting
                                        ? theme.textTheme.bodyMedium
                                        : theme.textTheme.titleMedium)
                                    ?.copyWith(color: ink),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: HxSpace.x3),
          Wrap(
            spacing: HxSpace.x2,
            runSpacing: HxSpace.x2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (chip != null)
                Container(
                  key: const ValueKey('home-greeting-chip'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: HxSpace.x3,
                    vertical: HxSpace.x1,
                  ),
                  decoration: BoxDecoration(
                    color: ink.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    chip,
                    style: theme.textTheme.labelMedium?.copyWith(color: ink),
                  ),
                ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: showGreeting ? ink : hx.primary,
                  // fixed-colour: white on the dark hero button
                  foregroundColor: showGreeting ? Colors.white : hx.onPrimary,
                  minimumSize: const Size(0, 44),
                ),
                onPressed: () => onAction(greeting.target),
                child: Text(greeting.actionLabel),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
