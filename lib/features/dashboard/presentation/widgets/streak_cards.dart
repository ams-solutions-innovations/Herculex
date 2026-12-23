import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/design_system/components/hx_doodle.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/dashboard/application/dashboard_providers.dart';
import 'package:herculex/features/dashboard/domain/streaks.dart';
import 'package:herculex/features/dashboard/presentation/widgets/block_figure.dart';
import 'package:herculex/features/dashboard/presentation/widgets/dashboard_shared.dart';
import 'package:herculex/features/shell/main_scaffold.dart';

/// Consecutive days of food logging (§18).
class NutritionStreakCard extends ConsumerWidget {
  const NutritionStreakCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(nutritionStreakProvider);
    return _StreakPill(
      label: 'Nutrition Streak',
      icon: Icons.restaurant,
      unit: s.current == 1 ? 'day' : 'days',
      streak: s,
      color: AppColors.macroProtein,
      block: HxBlock.food,
      doodle: HxDoodleId.meals,
      onTap: () =>
          ref.read(mainTabIndexProvider.notifier).state = MainTab.food.index,
    );
  }
}

/// Consecutive training weeks (§18). Weeks, not days, so rest days don't
/// break the run.
class WorkoutStreakCard extends ConsumerWidget {
  const WorkoutStreakCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(workoutStreakProvider);
    return _StreakPill(
      label: 'Workout Streak',
      icon: Icons.fitness_center,
      unit: s.current == 1 ? 'week' : 'weeks',
      streak: s,
      color: AppColors.primary,
      block: HxBlock.training,
      doodle: HxDoodleId.squatDay,
      onTap: () =>
          ref.read(mainTabIndexProvider.notifier).state = MainTab.train.index,
    );
  }
}

class _StreakPill extends StatelessWidget {
  final String label;
  final IconData icon;
  final String unit;
  final Streak streak;
  final Color color;
  final HxBlock block;
  final HxDoodleId doodle;
  final VoidCallback? onTap;

  const _StreakPill({
    required this.label,
    required this.icon,
    required this.unit,
    required this.streak,
    required this.color,
    required this.block,
    required this.doodle,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dim = streak.current == 0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompact = constraints.maxWidth < 220;

        if (context.hxLook.tintedCards) {
          return DashboardPill(
            onTap: onTap,
            block: block,
            padding: EdgeInsets.symmetric(
              horizontal: isCompact ? 14 : 20,
              vertical: isCompact ? 12 : 14,
            ),
            child: BlockFigure(
              doodle: doodle,
              label: label.toUpperCase(),
              value: '${streak.current} $unit',
              hint: streak.best > 0 ? 'Best ${streak.best} $unit' : null,
              action: streak.activeToday && streak.current > 0
                  ? Icon(
                      Icons.local_fire_department,
                      size: 20,
                      color: context.hx.onSurface,
                    )
                  : null,
            ),
          );
        }

        if (isCompact) {
          return DashboardPill(
            onTap: onTap,
            color: color,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: dim ? 0.08 : 0.15),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        icon,
                        size: 16,
                        color: dim ? AppColors.secondary : color,
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (streak.activeToday && streak.current > 0)
                          Icon(
                            Icons.local_fire_department,
                            size: 16,
                            color: color,
                          ),
                        Text(
                          '${streak.current}',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: dim ? AppColors.secondary : color,
                          ),
                        ),
                        const SizedBox(width: 2),
                        Text(
                          unit,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: AppColors.secondary,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    label,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (streak.best > 0)
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Best ${streak.best} $unit',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppColors.secondary,
                        fontSize: 10,
                      ),
                    ),
                  ),
              ],
            ),
          );
        }

        return DashboardPill(
          onTap: onTap,
          color: color,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: dim ? 0.08 : 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  icon,
                  size: 18,
                  color: dim ? AppColors.secondary : color,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (streak.best > 0)
                      Text(
                        'Best ${streak.best} $unit',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: AppColors.secondary,
                          fontSize: 10,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
              if (streak.activeToday && streak.current > 0) ...[
                Icon(Icons.local_fire_department, size: 18, color: color),
                const SizedBox(width: 4),
              ],
              Text(
                '${streak.current}',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: dim ? AppColors.secondary : color,
                ),
              ),
              const SizedBox(width: 4),
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(
                  unit,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.secondary,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
