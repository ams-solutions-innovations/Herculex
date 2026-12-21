import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/hx_card.dart';
import 'package:herculex/design_system/components/hx_doodle.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/dashboard/domain/home_greeting.dart';

/// The Sage Home card: time of day, one drawing, one sentence, one number,
/// one action. Pure display; the dashboard connects data and routing.
class HomeGreetingCard extends StatelessWidget {
  const HomeGreetingCard({
    super.key,
    required this.greeting,
    required this.onAction,
  });

  final HomeGreeting greeting;
  final ValueChanged<HomeGreetingTarget> onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final big = MediaQuery.textScalerOf(context).scale(14) / 14 > 1.3;
    final chip = greeting.chip;

    return HxCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HxDoodle(greeting.doodle, size: big ? 72 : 96),
          const SizedBox(width: HxSpace.x4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  container: true,
                  label: '${greeting.headline} ${greeting.sentence}',
                  child: ExcludeSemantics(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          greeting.kicker,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: hx.secondary,
                            letterSpacing: 0.8,
                          ),
                        ),
                        const SizedBox(height: HxSpace.x1),
                        Text(
                          greeting.headline,
                          style: theme.textTheme.titleLarge,
                        ),
                        const SizedBox(height: HxSpace.x1),
                        Text(
                          greeting.sentence,
                          style: theme.textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ),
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
                          color: theme.colorScheme.primary.withValues(
                            alpha: 0.12,
                          ),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          chip,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ),
                    FilledButton.tonal(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 44),
                      ),
                      onPressed: () => onAction(greeting.target),
                      child: Text(greeting.actionLabel),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
