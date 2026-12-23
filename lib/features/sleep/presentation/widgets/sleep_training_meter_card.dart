import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/glass_container.dart';
import 'package:herculex/design_system/components/hx_doodle.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/sleep/domain/sleep_weightlifting_impact.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_section_title.dart';

const _steps = ['Go easy', 'As planned', 'Go heavy'];

/// How hard today's training should be, on three steps, with the lifting
/// suggestion behind one button.
class SleepTrainingMeterCard extends StatelessWidget {
  const SleepTrainingMeterCard({
    super.key,
    required this.impact,
    required this.onDetails,
    this.action,
  });

  final SleepWeightliftingImpact impact;
  final VoidCallback onDetails;

  /// Sits under the headline, above "Training details": the Apply button.
  final Widget? action;

  static int stepOf(LiftingReadinessLevel level) => switch (level) {
    LiftingReadinessLevel.peak => 2,
    LiftingReadinessLevel.normal => 1,
    LiftingReadinessLevel.cautious || LiftingReadinessLevel.compromised => 0,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final step = stepOf(impact.readinessLevel);
    // On a tile the step is ink on a faint track; no hue reads on all of them.
    final track = context.hxTrack;
    final color = track == null
        ? [hx.warning, hx.domainRecovery, hx.success][step]
        : hx.onSurface;

    return GlassContainer(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SleepSectionTitle(
            "FOR TODAY'S TRAINING",
            trailing: context.hxLook.showsDoodles
                ? const HxDoodle(HxDoodleId.squatDay, size: 52)
                : null,
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              for (var i = 0; i < _steps.length; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: Column(
                    children: [
                      Container(
                        height: 8,
                        decoration: BoxDecoration(
                          color: i == step
                              ? color
                              : track ??
                                    hx.outlineVariant.withValues(alpha: 0.35),
                          borderRadius: HxRadius.pillAll,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _steps[i],
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: i == step ? hx.onSurface : hx.onSurfaceVariant,
                          fontWeight: i == step
                              ? FontWeight.w800
                              : FontWeight.normal,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Text(impact.headline, style: theme.textTheme.bodyMedium),
          ?action,
          TextButton(
            onPressed: onDetails,
            child: const Text('Training details'),
          ),
        ],
      ),
    );
  }
}
