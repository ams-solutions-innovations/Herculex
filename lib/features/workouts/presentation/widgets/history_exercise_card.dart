import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/utils/clock_format.dart';
import 'package:herculex/core/utils/units.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/features/workouts/domain/logging_metric.dart';
import 'package:herculex/features/workouts/domain/set_metric_format.dart';
import 'package:herculex/features/workouts/presentation/widgets/exercise_artwork.dart';
import 'package:herculex/features/workouts/presentation/widgets/history_colours.dart';

/// One finished exercise: a coloured head for the muscle, one row a set.
class HistoryExerciseCard extends ConsumerWidget {
  const HistoryExerciseCard({
    super.key,
    required this.workoutExercise,
    required this.exercise,
    required this.metric,
    this.isWeightedBodyweight = false,
  });

  final WorkoutExerciseData workoutExercise;
  final ExerciseCatalogData? exercise;

  /// What this exercise is measured in: a logged plank reads as `2:00` here,
  /// not as `0 kg × 0` (EXR-05).
  final LoggingMetric metric;
  final bool isWeightedBodyweight;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sets =
        ref
            .watch(setsForWorkoutExerciseProvider(workoutExercise.id))
            .valueOrNull
            ?.where((set) => set.isCompleted)
            .toList() ??
        const <SetEntryData>[];
    if (sets.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final hx = context.hx;
    final muscle = exercise?.primaryMuscle ?? '';
    final colour = muscleColour(context, muscle);
    final count = sets.length == 1 ? '1 set' : '${sets.length} sets';
    var working = 0;

    return Container(
      margin: const EdgeInsets.only(bottom: HxSpace.x3),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: hx.surfaceContainerLowest,
        borderRadius: HxRadius.xlAll,
        border: Border.all(color: hx.outlineVariant.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          Container(
            color: colour.fill,
            padding: const EdgeInsets.all(HxSpace.x3),
            child: Row(
              children: [
                if (exercise != null) ...[
                  ExerciseArtwork(
                    exercise: exercise!,
                    size: 44,
                    radius: 12,
                    equipmentVariant: workoutExercise.equipmentVariant,
                    fallbackColor: hx.surfaceContainerLowest,
                    glyphColor: hx.onSurface,
                  ),
                  const SizedBox(width: HxSpace.x3),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        exercise?.name ?? 'Exercise',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: hx.onSurface,
                        ),
                      ),
                      Text(
                        muscle.isEmpty ? count : '$muscle · $count',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: hx.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: HxSpace.x3,
              vertical: HxSpace.x2,
            ),
            child: Column(
              children: [
                for (final set in sets)
                  _SetRow(
                    badge: set.isWarmup ? 'W' : '${++working}',
                    badgeColour: set.isWarmup ? hx.warning : colour.accent,
                    value: SetMetricFormat.summariseSet(
                      set,
                      metric: metric,
                      weight: ref.watch(weightFormatProvider),
                      distance: ref.watch(distanceFormatProvider),
                      isWeightedBodyweight: isWeightedBodyweight,
                    ),
                    rpe: set.rpeX10,
                    time: set.completedAt == null
                        ? null
                        : formatClockTime(context, set.completedAt!),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SetRow extends StatelessWidget {
  const _SetRow({
    required this.badge,
    required this.badgeColour,
    required this.value,
    required this.rpe,
    required this.time,
  });

  final String badge;
  final Color badgeColour;
  final String value;
  final int? rpe;
  final String? time;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: HxSpace.x1),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: badgeColour.withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: Text(
              badge,
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w800,
                color: hx.onSurface,
              ),
            ),
          ),
          const SizedBox(width: HxSpace.x3),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (rpe case final rpe?) ...[
            _RpeChip(rpe: rpe / 10),
            const SizedBox(width: HxSpace.x3),
          ],
          if (time != null)
            Text(
              time!,
              style: theme.textTheme.bodySmall?.copyWith(color: hx.secondary),
            ),
        ],
      ),
    );
  }
}

/// Green while there was plenty left, red near the limit.
class _RpeChip extends StatelessWidget {
  const _RpeChip({required this.rpe});

  final double rpe;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final colour = rpe >= 9
        ? hx.danger
        : rpe >= 7.5
        ? hx.warning
        : hx.success;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: colour.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        'RPE ${rpe == rpe.roundToDouble() ? rpe.round() : rpe}',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: hx.onSurface,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
