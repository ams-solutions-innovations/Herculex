import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/components/hx_card.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/analytics/application/analytics_providers.dart';
import 'package:herculex/features/profile/domain/anthropometry.dart';
import 'package:herculex/features/programs/application/programs_providers.dart';
import 'package:herculex/features/programs/domain/programming_models.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/features/workouts/domain/exercise_ergonomics.dart';
import 'package:herculex/features/workouts/domain/logging_metric.dart';
import 'package:herculex/features/workouts/domain/progression_engine.dart';
import 'package:herculex/features/workouts/presentation/sheets/exercise_affinity_sheet.dart';
import 'package:herculex/features/workouts/presentation/sheets/progression_override_sheet.dart';

/// Personal preferences, programming and movement details.
class ExerciseSetupTab extends StatelessWidget {
  const ExerciseSetupTab({
    super.key,
    required this.exercise,
    required this.metric,
  });

  final ExerciseCatalogData exercise;
  final LoggingMetric metric;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _ProgrammingPreferenceCard(exercise: exercise),
        const SizedBox(height: 14),
        ErgonomicsCard(exercise: exercise),
        const SizedBox(height: 14),
        _ProgressionGoalCard(exercise: exercise),
        const SizedBox(height: 14),
        _ExerciseSetupCard(exercise: exercise, metric: metric),
      ],
    );
  }
}

class _ProgrammingPreferenceCard extends ConsumerWidget {
  const _ProgrammingPreferenceCard({required this.exercise});

  final ExerciseCatalogData exercise;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final selected =
        ref.watch(exerciseAffinityProvider(exercise.id)).asData?.value ??
        ExerciseAffinity.okay;
    final (category, affinityIcon) = ExerciseAffinitySheet.visualFor(selected);
    final affinityColor = context.hxInk(category);
    final affinityDesc = ExerciseAffinitySheet.descriptionFor(selected);

    return HxCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Programming preference',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Used by Smart exercise selection. “Never” is a hard filter.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.secondary,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              color: affinityColor.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: affinityColor.withValues(alpha: 0.35)),
            ),
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => ExerciseAffinitySheet.show(
                  context,
                  exercise: exercise,
                  currentAffinity: selected,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: affinityColor.withValues(alpha: 0.18),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          affinityIcon,
                          size: 20,
                          color: affinityColor,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              selected.label,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: affinityColor,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              affinityDesc,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: hx.secondary,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        Icons.keyboard_arrow_down_rounded,
                        color: hx.secondary,
                        size: 24,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            exercise.maxEffortEligibility == MaxEffortEligibility.eligible.id
                ? 'Eligible for Smart Max Effort selection.'
                : exercise.maxEffortEligibility ==
                      MaxEffortEligibility.advancedOnly.id
                ? 'Max Effort is available only as an advanced manual choice.'
                : 'Not suitable for Max Effort.',
            style: theme.textTheme.labelSmall?.copyWith(
              color: AppColors.secondary,
            ),
          ),
        ],
      ),
    );
  }
}

class ErgonomicsCard extends ConsumerWidget {
  const ErgonomicsCard({super.key, required this.exercise});

  final ExerciseCatalogData exercise;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final slug = exercise.movementSlug;
    if (slug == null) return const SizedBox.shrink();

    final profile = ref.watch(profileProvider).asData?.value;
    if (profile == null) return const SizedBox.shrink();

    final ratios = AnthropometryRatios(profile);
    if (!ratios.hasRequiredMeasurements) return const SizedBox.shrink();

    final ergoRepo = ref
        .watch(exerciseErgonomicsRepositoryProvider)
        .asData
        ?.value;
    if (ergoRepo == null) return const SizedBox.shrink();

    final ergonomics = ergoRepo.getForMovement(slug);
    if (ergonomics == null) return const SizedBox.shrink();

    final activeGuidance = <ErgonomicGuidance>[];

    // Legs / Femur
    if (ratios.legProportion == LegProportion.long) {
      final g =
          ergonomics.guidanceByRatio['long_femur'] ??
          ergonomics.guidanceByRatio['long_legs'];
      if (g != null) activeGuidance.add(g);
    } else if (ratios.legProportion == LegProportion.short) {
      final g =
          ergonomics.guidanceByRatio['short_femur'] ??
          ergonomics.guidanceByRatio['short_legs'];
      if (g != null) activeGuidance.add(g);
    }

    // Torso
    if (ratios.torsoProportion == TorsoProportion.short) {
      final g = ergonomics.guidanceByRatio['short_torso'];
      if (g != null) activeGuidance.add(g);
    } else if (ratios.torsoProportion == TorsoProportion.long) {
      final g = ergonomics.guidanceByRatio['long_torso'];
      if (g != null) activeGuidance.add(g);
    }

    // Arms
    if (ratios.armProportion == ArmProportion.long) {
      final g = ergonomics.guidanceByRatio['long_arms'];
      if (g != null) activeGuidance.add(g);
    } else if (ratios.armProportion == ArmProportion.short) {
      final g = ergonomics.guidanceByRatio['short_arms'];
      if (g != null) activeGuidance.add(g);
    }

    if (activeGuidance.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);

    return HxCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.accessibility_new, size: 20, color: AppColors.primary),
              const SizedBox(width: 8),
              Text(
                'Anthropometric Ergonomics',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Guidance tailored to your body proportions',
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.secondary,
            ),
          ),
          const SizedBox(height: 12),
          for (final item in activeGuidance) ...[
            Text(item.guidance, style: theme.textTheme.bodyMedium),
            if (item.sources.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'Sources: ${item.sources.join(", ")}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: AppColors.secondary,
                ),
              ),
            ],
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}

class _ProgressionGoalCard extends ConsumerWidget {
  final ExerciseCatalogData exercise;

  const _ProgressionGoalCard({required this.exercise});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progressionAsync = ref.watch(
      exerciseProgressionProvider(exercise.id),
    );
    final theme = Theme.of(context);
    final hx = context.hx;

    return HxCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Progression Strategy',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              IconButton(
                icon: Icon(Icons.edit_outlined, size: 20, color: hx.primary),
                tooltip: 'Configure Progression',
                onPressed: () => ProgressionOverrideSheet.show(
                  context,
                  exerciseId: exercise.id,
                  exerciseName: exercise.name,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          progressionAsync.when(
            loading: () => const _CardLoading(),
            error: (e, _) => Text('Could not load progression: $e'),
            data: (progression) {
              if (progression == null || !progression.enabled) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Double Progression (Default: Muscle Gain)',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Rep target: 8–12 reps · Weekly increase: +2.5%',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.secondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    InkWell(
                      onTap: () => ProgressionOverrideSheet.show(
                        context,
                        exerciseId: exercise.id,
                        exerciseName: exercise.name,
                      ),
                      child: Text(
                        'Customize progression goal…',
                        style: TextStyle(
                          color: hx.primary,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                );
              }

              final goal = ProgressionGoal.values.firstWhere(
                (g) => g.name == progression.goal,
                orElse: () => ProgressionGoal.muscleGain,
              );

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: hx.primary.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          goal.label,
                          style: TextStyle(
                            color: hx.primary,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${goal.repsMin}–${goal.repsMax} reps',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Weekly increase: +${progression.weeklyIncreasePct.toStringAsFixed(1)}%',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.secondary,
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _ExerciseSetupCard extends ConsumerWidget {
  const _ExerciseSetupCard({required this.exercise, required this.metric});

  final ExerciseCatalogData exercise;
  final LoggingMetric metric;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hx = context.hx;
    final snapshot = ref.watch(trainingSnapshotProvider).asData?.value;
    final muscleRows =
        snapshot?.exerciseMuscles
            .where((row) => row.exerciseId == exercise.id)
            .toList() ??
        const <ExerciseMuscleData>[];

    final muscleSummary = _muscleSummary(muscleRows, exercise.primaryMuscle);
    final attachments = _attachmentLabels(exercise.attachments);
    final details = <(String, String)>[
      ('Equipment', exercise.equipment),
      ('Load type', _humanize(exercise.modality)),
      ('Exercise type', _humanize(exercise.mechanics)),
      ('Force', _humanize(exercise.force)),
      ('Movement plane', _humanize(exercise.plane)),
      (
        'Movement pattern',
        _humanize(
          exercise.movementPatternRaw ??
              exercise.movementPattern ??
              exercise.mechanics,
        ),
      ),
      ('Logged as', metric.label),
      ('Rest target', _restTarget(exercise.defaultRestSeconds)),
      ('CNS demand', '${exercise.cnsScore} / 10'),
      ('Recovery impact', '${exercise.recoveryImpact} / 5'),
      ('Muscles involved', muscleSummary),
      if (attachments.isNotEmpty) ('Attachments', attachments.join(' · ')),
      if (exercise.aka?.trim().isNotEmpty ?? false)
        ('Also known as', exercise.aka!.trim()),
      if (exercise.supportsWeightedBodyweight)
        ('Bodyweight loading', 'Added weight supported'),
      if (!exercise.isCustom)
        ('Catalog review', exercise.isReviewed ? 'Reviewed' : 'Needs review'),
    ];

    return HxCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.fact_check_outlined, color: hx.primary, size: 20),
              const SizedBox(width: 8),
              Text(
                'Movement details',
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final width = (constraints.maxWidth - 10) / 2;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final (label, value) in details)
                    SizedBox(
                      width: width,
                      child: _SetupValueTile(label: label, value: value),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  String _muscleSummary(List<ExerciseMuscleData> rows, String fallback) {
    String names(String role) => rows
        .where((row) => row.role == role)
        .map((row) => row.muscle)
        .toSet()
        .join(', ');

    final primary = names('primary');
    final secondary = names('secondary');
    final stabilizers = names('stabilizer');
    final lines = <String>[];
    if (primary.isNotEmpty) lines.add('Primary: $primary');
    if (secondary.isNotEmpty) lines.add('Assist: $secondary');
    if (stabilizers.isNotEmpty) lines.add('Stabilizers: $stabilizers');
    return lines.isEmpty ? fallback : lines.join('\n');
  }

  List<String> _attachmentLabels(String? raw) {
    if (raw == null || raw.isEmpty) return const [];
    try {
      final values = jsonDecode(raw);
      if (values is List) return values.whereType<String>().toList();
    } on FormatException {
      return [raw];
    }
    return const [];
  }

  String _humanize(String value) => value
      .split(RegExp(r'[_\s]+'))
      .where((part) => part.isNotEmpty)
      .map((part) => '${part[0].toUpperCase()}${part.substring(1)}')
      .join(' ');

  String _restTarget(int seconds) {
    if (seconds < 60) return '$seconds sec';
    final minutes = seconds ~/ 60;
    final remainder = seconds % 60;
    return remainder == 0 ? '$minutes min' : '$minutes min $remainder sec';
  }
}

class _SetupValueTile extends StatelessWidget {
  const _SetupValueTile({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: hx.surfaceVariant.withValues(alpha: 0.48),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: hx.outlineVariant.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: hx.secondary,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.45,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            value,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
              height: 1.25,
            ),
          ),
        ],
      ),
    );
  }
}

class _CardLoading extends StatelessWidget {
  const _CardLoading();

  @override
  Widget build(BuildContext context) => const SizedBox(
    height: 44,
    child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
  );
}
