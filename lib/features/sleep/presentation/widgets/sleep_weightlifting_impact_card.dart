// lib/features/sleep/presentation/widgets/sleep_weightlifting_impact_card.dart
import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/glass_container.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/sleep/domain/sleep_weightlifting_impact.dart';

/// What last night's sleep suggests for today's lifting. Rule-based estimates,
/// labelled as such, never measurements.
class SleepWeightliftingImpactCard extends StatelessWidget {
  final SleepWeightliftingImpact impact;

  const SleepWeightliftingImpactCard({super.key, required this.impact});

  Color _badgeColor(BuildContext context, LiftingReadinessLevel level) {
    switch (level) {
      case LiftingReadinessLevel.peak:
        return context.hxSwap(const Color(0xFF10B981), (hx) => hx.success);
      case LiftingReadinessLevel.normal:
        return context.hxSwap(
          const Color(0xFF6366F1),
          (hx) => hx.domainRecovery,
        );
      case LiftingReadinessLevel.cautious:
        return context.hxSwap(const Color(0xFFF59E0B), (hx) => hx.warning);
      case LiftingReadinessLevel.compromised:
        return context.hxSwap(const Color(0xFFEF4444), (hx) => hx.danger);
    }
  }

  IconData _badgeIcon(LiftingReadinessLevel level) {
    switch (level) {
      case LiftingReadinessLevel.peak:
        return Icons.offline_bolt_rounded;
      case LiftingReadinessLevel.normal:
        return Icons.fitness_center_rounded;
      case LiftingReadinessLevel.cautious:
        return Icons.warning_amber_rounded;
      case LiftingReadinessLevel.compromised:
        return Icons.bedtime_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accentColor = _badgeColor(context, impact.readinessLevel);

    return GlassContainer(
      padding: const EdgeInsets.all(20),
      color: accentColor.withValues(alpha: 0.05),
      border: Border.all(color: accentColor.withValues(alpha: 0.3)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  _badgeIcon(impact.readinessLevel),
                  color: accentColor,
                  size: 22,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      impact.statusBadge,
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: accentColor,
                        letterSpacing: 1.0,
                        fontSize: 11,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      impact.headline,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Lifting modifiers
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: AppColors.outlineVariant.withValues(alpha: 0.3),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildMetricCol(
                  label: 'VOLUME MOD',
                  value: '${(impact.volumeFactor * 100).round()}%',
                  subtitle: impact.volumeFactor < 1.0
                      ? '-${((1.0 - impact.volumeFactor) * 100).round()}% sets'
                      : 'Full capacity',
                  color: accentColor,
                  theme: theme,
                ),
                Container(
                  width: 1,
                  height: 36,
                  color: context.hx.outlineVariant.withValues(alpha: 0.4),
                ),
                _buildMetricCol(
                  label: 'STRENGTH',
                  value: '${impact.strengthCapacityPercent}%',
                  subtitle: 'Estimate',
                  color: context.hxSwap(
                    const Color(0xFF06B6D4),
                    (hx) => hx.domainFasting,
                  ),
                  theme: theme,
                ),
                Container(
                  width: 1,
                  height: 36,
                  color: context.hx.outlineVariant.withValues(alpha: 0.4),
                ),
                _buildMetricCol(
                  label: 'TARGET RPE',
                  value: '≤ ${impact.maxRecommendedRpe.toStringAsFixed(1)}',
                  subtitle: 'Exertion cap',
                  color: context.hxSwap(
                    const Color(0xFFF59E0B),
                    (hx) => hx.warning,
                  ),
                  theme: theme,
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // What the night means for focus and recovery
          Text(
            'WHAT IT MEANS FOR TRAINING',
            style: theme.textTheme.labelSmall?.copyWith(
              color: AppColors.secondary,
              letterSpacing: 1.0,
              fontSize: 10,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 10),
          _buildPhysioCard(
            title: 'Alertness and coordination',
            description: impact.alertnessExplanation,
            icon: Icons.psychology_rounded,
            color: context.hxSwap(
              const Color(0xFF8B5CF6),
              (hx) => hx.domainRecovery,
            ),
            theme: theme,
          ),
          const SizedBox(height: 10),
          _buildPhysioCard(
            title: 'Recovery',
            description: impact.muscleRepairExplanation,
            icon: Icons.healing_rounded,
            color: context.hxSwap(const Color(0xFF10B981), (hx) => hx.success),
            theme: theme,
          ),
          const SizedBox(height: 20),

          // Suggestions for today's session
          Text(
            'SUGGESTIONS FOR TODAY',
            style: theme.textTheme.labelSmall?.copyWith(
              color: AppColors.secondary,
              letterSpacing: 1.0,
              fontSize: 10,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 10),
          ...impact.tacticalTips.map(
            (tip) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    margin: const EdgeInsets.only(top: 4),
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.check_rounded,
                      size: 10,
                      color: accentColor,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      tip,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurface,
                        fontSize: 12,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Estimates from simple rules about your sleep, not measurements. '
            'Adjust to how you feel.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.tertiary,
              fontSize: 10,
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMetricCol({
    required String label,
    required String value,
    required String subtitle,
    required Color color,
    required ThemeData theme,
  }) {
    return Column(
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: AppColors.secondary,
            fontSize: 9,
            letterSpacing: 0.5,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
            color: color,
            fontSize: 15,
          ),
        ),
        Text(
          subtitle,
          style: theme.textTheme.bodySmall?.copyWith(
            color: AppColors.tertiary,
            fontSize: 9,
          ),
        ),
      ],
    );
  }

  Widget _buildPhysioCard({
    required String title,
    required String description,
    required IconData icon,
    required Color color,
    required ThemeData theme,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.15)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: color,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  description,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.secondary,
                    fontSize: 11,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
