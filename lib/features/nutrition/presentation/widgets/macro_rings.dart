import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/hx_progress_ring.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/theme/progress_scale.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/nutrition/domain/daily_totals.dart';
import 'package:herculex/features/nutrition/domain/macro_targets.dart';

class MacroRings extends StatelessWidget {
  final DailyTotals totals;
  final MacroTargets? targets;

  const MacroRings({super.key, required this.totals, required this.targets});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = targets;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        _Ring(
          label: 'KCAL',
          current: totals.kcal.round(),
          target: t?.kcal,
          theme: theme,
        ),
        _Ring(
          label: 'PROTEIN',
          current: totals.proteinG.round(),
          target: t?.proteinG,
          theme: theme,
          unit: 'g',
        ),
        _Ring(
          label: 'CARBS',
          current: totals.carbsG.round(),
          target: t?.carbsG,
          theme: theme,
          unit: 'g',
        ),
        _Ring(
          label: 'FATS',
          current: totals.fatG.round(),
          target: t?.fatG,
          theme: theme,
          unit: 'g',
        ),
      ],
    );
  }
}

class _Ring extends StatelessWidget {
  final String label;
  final int current;
  final int? target;
  final ThemeData theme;
  final String unit;

  const _Ring({
    required this.label,
    required this.current,
    required this.target,
    required this.theme,
    this.unit = '',
  });

  @override
  Widget build(BuildContext context) {
    final goal = target;
    final hasGoal = goal != null && goal > 0;
    final pct = hasGoal ? (current / goal).clamp(0.0, 1.0) : 0.0;
    // Green → amber as the goal nears, red only past it. The ring stays one
    // scale for all four so a colour never means two things on this row.
    final color = hasGoal
        ? HxProgressScale.colorOf(context.hx, value: current, goal: goal)
        : AppColors.secondary;
    final spoken = hasGoal
        ? '$label $current of $goal$unit'
        : '$label $current$unit';
    return Semantics(
      label: spoken,
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          HxProgressRing(
            size: 64,
            strokeWidth: 6,
            value: pct,
            color: color,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$current$unit',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                if (hasGoal)
                  Text(
                    '/$goal',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.secondary,
                      fontSize: 9,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: AppColors.secondary,
              letterSpacing: 1.0,
              fontSize: 9,
            ),
          ),
        ],
      ),
    );
  }
}
