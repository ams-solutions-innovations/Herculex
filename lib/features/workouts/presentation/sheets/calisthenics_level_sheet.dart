import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/utils/units.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/features/workouts/application/calisthenics_providers.dart';
import 'package:herculex/features/workouts/domain/calisthenics_progression.dart';
import 'package:herculex/features/workouts/presentation/widgets/exercise_artwork.dart';

class CalisthenicsPick {
  const CalisthenicsPick(
    this.exercise,
    this.level,
    this.value,
    this.load, {
    this.targetSets = CalisthenicsProgression.requiredSets,
    this.repsMin,
    this.repsMax,
    this.plannedIntent,
  });
  final ExerciseCatalogData exercise;
  final CalisthenicsLevel level;
  final int? value;
  final double? load;
  final int targetSets;
  final int? repsMin;
  final int? repsMax;
  final String? plannedIntent;
}

class CalisthenicsLevelSheet extends ConsumerWidget {
  const CalisthenicsLevelSheet({
    super.key,
    required this.path,
    required this.catalog,
  });
  final CalisthenicsPath path;
  final List<ExerciseCatalogData> catalog;

  static Future<CalisthenicsPick?> show(
    BuildContext context,
    CalisthenicsPath path,
    List<ExerciseCatalogData> catalog,
  ) => showModalBottomSheet<CalisthenicsPick>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
    ),
    builder: (_) => CalisthenicsLevelSheet(path: path, catalog: catalog),
  );

  Widget _buildLevelTile({
    required BuildContext context,
    required CalisthenicsLevel level,
    required ExerciseCatalogData exercise,
    required CalisthenicsRecommendation? recommendation,
    required WeightFormat weightFmt,
  }) {
    final isRecommended = recommendation?.target.key == level.key;
    final levelPlan = recommendation?.planFor(level);
    final subtitle = _subtitleFor(
      level: level,
      levelPlan: levelPlan,
      isRecommended: isRecommended,
      weightFmt: weightFmt,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: isRecommended
                ? AppColors.primary
                : AppColors.outlineVariant.withValues(alpha: 0.4),
            width: isRecommended ? 1.5 : 1.0,
          ),
        ),
        tileColor: AppColors.surfaceContainer,
        leading: ExerciseArtwork(
          exercise: exercise,
          size: 44,
          radius: 8,
          equipmentVariant: level.variant,
        ),
        title: Text(
          level.label,
          style: Theme.of(
            context,
          ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          subtitle,
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: AppColors.secondary),
        ),
        trailing: isRecommended
            ? Icon(Icons.recommend_outlined, color: AppColors.primary)
            : Icon(Icons.add, color: AppColors.primary),
        onTap: () async {
          if (recommendation?.ready == true &&
              recommendation!.target.key == level.key &&
              levelPlan?.hasHistory != true) {
            final confirmed = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('Try the next level?'),
                content: const Text(
                  'Were your qualifying sets controlled, pain-free and through full range? Start with the low end of the new range. You can return to an easier level at any time.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Keep current level'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Yes, try it'),
                  ),
                ],
              ),
            );
            if (confirmed != true || !context.mounted) return;
          }
          final suggested = recommendation?.target.key == level.key;
          if (level.isAmrap) {
            Navigator.pop(
              context,
              CalisthenicsPick(
                exercise,
                level,
                null,
                null,
                targetSets:
                    levelPlan?.targetSets ??
                    CalisthenicsProgression.requiredSets,
                plannedIntent: 'amrap',
              ),
            );
            return;
          }
          if (level.isWeighted) {
            final minReps = levelPlan?.repsMin ?? level.min;
            final maxReps = levelPlan?.repsMax ?? level.max;
            final targetValue =
                levelPlan?.targetReps ??
                (suggested ? recommendation!.value : minReps);
            final targetLoad =
                levelPlan?.load ??
                (suggested
                    ? recommendation!.load
                    : path.weightedStartingLoadKg);
            Navigator.pop(
              context,
              CalisthenicsPick(
                exercise,
                level,
                targetValue,
                targetLoad,
                targetSets:
                    levelPlan?.targetSets ??
                    CalisthenicsProgression.requiredSets,
                repsMin: minReps,
                repsMax: maxReps,
              ),
            );
            return;
          }
          Navigator.pop(
            context,
            CalisthenicsPick(
              exercise,
              level,
              suggested
                  ? recommendation!.value
                  : (levelPlan?.targetReps ?? level.min),
              suggested ? recommendation!.load : (levelPlan?.load ?? 0),
              targetSets:
                  levelPlan?.targetSets ?? CalisthenicsProgression.requiredSets,
            ),
          );
        },
      ),
    );
  }

  String _formatLoad(double kg, WeightFormat weightFmt) {
    final display = weightFmt.toDisplay(kg);
    final numText = display == display.roundToDouble()
        ? display.toInt().toString()
        : (display * 10 == (display * 10).roundToDouble()
              ? display.toStringAsFixed(1)
              : display.toStringAsFixed(2));
    return '+$numText ${weightFmt.suffix}';
  }

  String _subtitleFor({
    required CalisthenicsLevel level,
    required CalisthenicsLevelPlan? levelPlan,
    required bool isRecommended,
    required WeightFormat weightFmt,
  }) {
    final recSuffix = isRecommended ? ' · Recommended' : '';
    if (level.isAmrap) {
      if (levelPlan != null && levelPlan.hasHistory) {
        return '${level.prescription} · Last: ${levelPlan.lastRepsSummary}$recSuffix';
      }
      return '${level.prescription} · Max controlled reps$recSuffix';
    }
    if (level.isWeighted) {
      final sets =
          levelPlan?.targetSets ?? CalisthenicsProgression.requiredSets;
      final minReps = levelPlan?.repsMin ?? level.min;
      final maxReps = levelPlan?.repsMax ?? level.max;
      final load = levelPlan?.load ?? path.weightedStartingLoadKg;
      final loadText = _formatLoad(load, weightFmt);
      if (levelPlan != null && levelPlan.hasHistory) {
        final nextReps = levelPlan.targetReps ?? minReps;
        return '$sets × $minReps–$maxReps · Double progression · Next: $loadText × $nextReps$recSuffix';
      }
      return '$sets × $minReps–$maxReps · Double progression · Start: $loadText$recSuffix';
    }
    return '${level.prescription}$recSuffix';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(calisthenicsRecommendationsProvider);
    final recommendation = state.valueOrNull?[path.id];
    WeightFormat weightFmt;
    try {
      weightFmt = ref.watch(weightFormatProvider);
    } catch (_) {
      weightFmt = const WeightFormat(MeasurementUnit.metric);
    }
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .8,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(20),
          children: [
            Text(path.label, style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 12),
            if (state.isLoading) const LinearProgressIndicator(),
            Text(
              recommendation?.reason ??
                  'Choose a comfortable variation. History is unavailable; levels remain selectable.',
            ),
            const SizedBox(height: 8),
            const Text(
              'Levels are movement-specific. Count controlled full-range reps; for unilateral movements, meet the target on each side.',
            ),
            const SizedBox(height: 12),
            for (final level in path.levels)
              if (catalog.any(
                (e) =>
                    e.slug == level.slug &&
                    (level.variant != 'weighted' ||
                        e.supportsWeightedBodyweight),
              ))
                _buildLevelTile(
                  context: context,
                  level: level,
                  exercise: catalog.firstWhere((e) => e.slug == level.slug),
                  recommendation: recommendation,
                  weightFmt: weightFmt,
                ),
            for (final slug in path.parallelSlugs)
              for (final exercise in catalog.where((e) => e.slug == slug))
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(
                        color: AppColors.outlineVariant.withValues(alpha: 0.4),
                      ),
                    ),
                    tileColor: AppColors.surfaceContainer,
                    leading: ExerciseArtwork(
                      exercise: exercise,
                      size: 44,
                      radius: 8,
                    ),
                    title: Text(
                      exercise.name,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      'Technique branch · does not unlock strict strength levels',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.secondary,
                      ),
                    ),
                    trailing: Icon(Icons.add, color: AppColors.primary),
                    onTap: () => Navigator.pop(
                      context,
                      CalisthenicsPick(
                        exercise,
                        CalisthenicsLevel(
                          slug,
                          'bodyweight',
                          'Technique',
                          min: 2,
                          max: 5,
                        ),
                        2,
                        0,
                      ),
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
