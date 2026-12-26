import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/hx_progress_ring.dart';
import 'package:herculex/design_system/components/hx_rolling_number.dart';
import 'package:herculex/design_system/theme/progress_scale.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/nutrition/domain/daily_totals.dart';
import 'package:herculex/features/nutrition/domain/food_insights.dart';
import 'package:herculex/features/nutrition/domain/macro_targets.dart';

/// The top of the Nutrient Overview: how much of today's energy is used, and
/// where it came from.
///
/// Two different percentages live on this screen, so each says what it is a
/// share *of*: the ring is a share of the **goal**, the split below it is a
/// share of the day's **energy**.
class EnergyHeroCard extends StatelessWidget {
  const EnergyHeroCard({
    super.key,
    required this.totals,
    required this.targets,
  });

  final DailyTotals totals;
  final MacroTargets? targets;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final theme = Theme.of(context);
    final eaten = totals.kcal.round();
    final goal = targets?.kcal;
    final hasGoal = goal != null && goal > 0;
    final over = hasGoal && HxProgressScale.isOver(eaten, goal);
    final color = hasGoal
        ? HxProgressScale.colorOf(hx, value: eaten, goal: goal)
        : hx.onSurfaceVariant;
    final difference = hasGoal ? (goal - eaten).abs() : 0;

    return Container(
      padding: const EdgeInsets.all(HxSpace.x5),
      decoration: BoxDecoration(
        color: hx.surfaceContainer,
        borderRadius: HxRadius.xlAll,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'ENERGY',
            style: theme.textTheme.labelSmall?.copyWith(
              color: hx.onSurfaceVariant,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: HxSpace.x4),
          Row(
            children: [
              Semantics(
                label: hasGoal
                    ? '$eaten of $goal kilocalories'
                    : '$eaten kilocalories',
                excludeSemantics: true,
                child: HxProgressRing(
                  key: const ValueKey('energy-ring'),
                  size: 136,
                  strokeWidth: 14,
                  value: hasGoal ? eaten / goal : 0,
                  color: color,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '$eaten',
                        style: theme.textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          height: 1,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'kcal eaten',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: hx.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: HxSpace.x5),
              Expanded(
                child: hasGoal
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          HxRollingNumber(
                            '$difference',
                            key: const ValueKey('energy-difference'),
                            style: theme.textTheme.displaySmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: color,
                              height: 1,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            over ? 'kcal over' : 'kcal left',
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: color,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: HxSpace.x3),
                          Text(
                            'Goal $goal kcal · ${(eaten / goal * 100).round()}% of it',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: hx.onSurfaceVariant,
                            ),
                          ),
                        ],
                      )
                    : Text(
                        'No calorie goal set yet.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: hx.onSurfaceVariant,
                        ),
                      ),
              ),
            ],
          ),
          const SizedBox(height: HxSpace.x5),
          Divider(height: 1, color: hx.outlineVariant.withValues(alpha: 0.5)),
          const SizedBox(height: HxSpace.x4),
          EnergySplit(totals: totals),
        ],
      ),
    );
  }
}

/// Where today's energy came from: one stacked bar and, under it, each
/// macro's share *of the day's energy* with the grams behind it.
class EnergySplit extends StatelessWidget {
  const EnergySplit({super.key, required this.totals});

  final DailyTotals totals;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final theme = Theme.of(context);
    final split = MacroSplit.fromGrams(
      proteinG: totals.proteinG,
      carbsG: totals.carbsG,
      fatG: totals.fatG,
    );
    final entries = [
      ('Protein', split.proteinShare, totals.proteinG, hx.macroProtein),
      ('Carbs', split.carbsShare, totals.carbsG, hx.macroCarbs),
      ('Fat', split.fatShare, totals.fatG, hx.macroFat),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "WHERE TODAY'S ENERGY CAME FROM",
          style: theme.textTheme.labelSmall?.copyWith(
            color: hx.onSurfaceVariant,
            letterSpacing: 1.0,
          ),
        ),
        const SizedBox(height: HxSpace.x3),
        ClipRRect(
          borderRadius: HxRadius.pillAll,
          child: SizedBox(
            height: 14,
            // A day with no macros (supplements only) has no split to draw:
            // an empty track reads better than three zero-width segments.
            child: split.totalKcal <= 0
                ? ColoredBox(color: hx.surfaceVariant)
                : Row(
                    // The segments have no height of their own.
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final e in entries)
                        // A macro at 0 % has no segment (a zero flex would
                        // let the bar grow without bound).
                        if ((e.$2 * 1000).round() > 0)
                          Expanded(
                            flex: (e.$2 * 1000).round(),
                            child: Padding(
                              padding: const EdgeInsets.only(right: 2),
                              child: ColoredBox(color: e.$4),
                            ),
                          ),
                    ],
                  ),
          ),
        ),
        const SizedBox(height: HxSpace.x4),
        Row(
          children: [
            for (final e in entries)
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 9,
                          height: 9,
                          decoration: BoxDecoration(
                            color: e.$4,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          e.$1,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: hx.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      split.totalKcal <= 0 ? '—' : '${(e.$2 * 100).round()}%',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '${e.$3.round()} g',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: hx.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}
