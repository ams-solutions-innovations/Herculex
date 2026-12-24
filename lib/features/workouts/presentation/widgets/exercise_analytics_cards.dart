import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/components/hx_card.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/analytics/application/analytics_providers.dart';
import 'package:herculex/features/workouts/domain/equipment_variants.dart';
import 'package:herculex/features/workouts/domain/logging_metric.dart';
import 'package:herculex/features/workouts/domain/one_rep_max.dart';

class ResistanceProfileCard extends ConsumerWidget {
  final int exerciseId;
  final LoggingMetric metric;

  const ResistanceProfileCard({
    super.key,
    required this.exerciseId,
    required this.metric,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!metric.isRepBased) return const SizedBox.shrink();

    final snapshotAsync = ref.watch(trainingSnapshotProvider);
    return snapshotAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (snapshot) {
        double maxRaw = 0;
        double maxAccommodating = 0;
        bool hasAccommodating = false;

        for (final resolved in snapshot.sets) {
          if (resolved.exercise.id != exerciseId ||
              isMachineAssistedPullup(resolved.exercise.slug)) {
            continue;
          }

          final e1rm =
              OneRepMax.estimate(
                weightKg: resolved.effectiveKg,
                reps: resolved.set.reps,
              ) ??
              resolved.effectiveKg;

          final hasBandsOrChains =
              resolved.bands.isNotEmpty || (resolved.set.chainsKg ?? 0) > 0;
          if (hasBandsOrChains) {
            hasAccommodating = true;
            if (e1rm > maxAccommodating) maxAccommodating = e1rm;
          } else {
            if (e1rm > maxRaw) maxRaw = e1rm;
          }
        }

        if (!hasAccommodating || maxRaw == 0 || maxAccommodating == 0) {
          return const SizedBox.shrink();
        }

        final diff = maxAccommodating - maxRaw;
        final dartDiffStr = diff > 0
            ? "+${diff.toStringAsFixed(1)}kg"
            : "${diff.toStringAsFixed(1)}kg";
        final pctStr = ((diff / maxRaw) * 100).toStringAsFixed(0);

        final isStrongerWithResistance = diff > 0;

        return HxCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Resistance Profile',
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  StatBox(
                    label: 'Raw 1RM',
                    value: '${maxRaw.toStringAsFixed(1)}kg',
                  ),
                  const SizedBox(width: 10),
                  StatBox(
                    label: 'With Bands/Chains',
                    value: '${maxAccommodating.toStringAsFixed(1)}kg',
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                isStrongerWithResistance
                    ? 'You are stronger with accommodating resistance ($dartDiffStr / $pctStr%). This suggests your lockout is strong, but you might be weaker at the bottom of the movement.'
                    : 'You are weaker with accommodating resistance ($dartDiffStr / $pctStr%). This suggests your lockout might need work or the resistance curve is challenging.',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: AppColors.secondary),
              ),
            ],
          ),
        );
      },
    );
  }
}

class StatBox extends StatelessWidget {
  final String label;
  final String value;

  const StatBox({super.key, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: context.hxFlat(
          BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                hx.primary.withValues(alpha: 0.12),
                hx.tertiary.withValues(alpha: 0.06),
              ],
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: hx.outlineVariant.withValues(alpha: 0.45),
            ),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: hx.secondary),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
            ),
          ],
        ),
      ),
    );
  }
}

class CalisthenicsStatsCard extends ConsumerWidget {
  final ExerciseCatalogData exercise;
  final LoggingMetric metric;

  const CalisthenicsStatsCard({
    super.key,
    required this.exercise,
    required this.metric,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!metric.isRepBased) return const SizedBox.shrink();
    if (!exercise.supportsWeightedBodyweight &&
        exercise.modality != 'bodyweight' &&
        exercise.modality != 'weighted') {
      return const SizedBox.shrink();
    }

    final snapshotAsync = ref.watch(trainingSnapshotProvider);
    return snapshotAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (snapshot) {
        int maxRepsSet = 0;
        int maxRepsSession = 0;
        double maxFreeweight1rm = 0;
        double maxWeighted1rm = 0;

        final sessionReps = <DateTime, int>{};

        for (final resolved in snapshot.sets) {
          if (resolved.exercise.id != exercise.id) continue;

          final reps = resolved.set.reps;
          if (reps > maxRepsSet) maxRepsSet = reps;

          final date = resolved.session.endedAt ?? resolved.session.startedAt;
          final day = DateTime(date.year, date.month, date.day);

          sessionReps[day] = (sessionReps[day] ?? 0) + reps;

          if (isMachineAssistedPullup(resolved.exercise.slug)) continue;
          final e1rm =
              OneRepMax.estimate(
                weightKg: resolved.effectiveKg,
                reps: resolved.set.reps,
              ) ??
              resolved.effectiveKg;

          final isWeighted =
              resolved.equipmentVariant == 'weighted' ||
              (resolved.set.weightKg > 0);
          if (isWeighted) {
            if (e1rm > maxWeighted1rm) maxWeighted1rm = e1rm;
          } else {
            if (e1rm > maxFreeweight1rm) maxFreeweight1rm = e1rm;
          }
        }

        for (final reps in sessionReps.values) {
          if (reps > maxRepsSession) maxRepsSession = reps;
        }

        if (maxRepsSet == 0) return const SizedBox.shrink();

        return HxCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Calisthenics Stats',
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  StatBox(label: 'Max Reps / Set', value: '${maxRepsSet}x'),
                  const SizedBox(width: 10),
                  StatBox(
                    label: 'Max Reps / Session',
                    value: '${maxRepsSession}x',
                  ),
                ],
              ),
              if (maxFreeweight1rm > 0 && maxWeighted1rm > 0) ...[
                const SizedBox(height: 12),
                Text(
                  'Freeweight 1RM: ${maxFreeweight1rm.toStringAsFixed(1)}kg\nWeighted 1RM: ${maxWeighted1rm.toStringAsFixed(1)}kg',
                  style: TextStyle(color: AppColors.secondary, fontSize: 13),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
