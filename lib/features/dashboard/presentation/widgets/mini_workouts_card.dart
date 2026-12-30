import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/design_system/components/hx_doodle.dart';
import 'package:herculex/design_system/theme/haptics.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/dashboard/presentation/widgets/dashboard_shared.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/features/workouts/data/micro_workouts_repository.dart';
import 'package:herculex/features/workouts/presentation/sheets/exercise_picker_sheet.dart';
import 'package:herculex/features/workouts/presentation/widgets/exercise_artwork.dart';
import 'package:herculex/features/workouts/presentation/widgets/mini_workout_segmented_progress.dart';
import 'package:herculex/features/workouts/presentation/widgets/mini_workout_sparkles.dart';

/// Mini Workouts checklist widget (§20). Renders an interactive task list of
/// micro-workouts for today with segmented progress dots, spring celebration
/// animations, and direct access to full habit management.
class MiniWorkoutsCard extends ConsumerWidget {
  const MiniWorkoutsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hx = context.hx;
    final todayAsync = ref.watch(microWorkoutsTodayProvider);
    final repo = ref.watch(microWorkoutsRepositoryProvider);
    final done = context.hxSwap(const Color(0xFF10B981), (hx) => hx.success);
    // Orange on the orange tile does not read.
    final open = context.hxSwap(hx.domainTraining, (hx) => hx.onSurface);
    final mark = cardMark(
      context,
      HxDoodleId.squatDay,
      Icon(Icons.checklist_rounded, color: hx.domainTraining, size: 20),
      size: 32,
    );
    final title = dashboardTitle(
      context,
      'Mini Workouts',
      maxLines: context.hxLook.tintedCards ? 2 : 1,
      marked: !context.hxLook.showsDoodles,
    );

    return dashboardCard(
      accent: hx.domainTraining,
      block: HxBlock.training,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── 1. Card Header ──
          todayAsync.maybeWhen(
            data: (list) {
              int completed = 0;
              int target = 0;
              for (final item in list) {
                completed += item.completedToday;
                target += item.microWorkout.timesPerDay;
              }
              final isAllDone = target > 0 && completed >= target;

              return Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: InkWell(
                      onTap: () => context.push(AppRoutes.microWorkouts),
                      borderRadius: BorderRadius.circular(8),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          mark,
                          const SizedBox(width: 6),
                          Flexible(child: title),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: hx.onSurfaceVariant.withValues(alpha: 0.7),
                            size: 16,
                          ),
                        ],
                      ),
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (target > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2.5,
                          ),
                          decoration: BoxDecoration(
                            color: isAllDone
                                ? done.withValues(alpha: 0.18)
                                : hx.domainTraining.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: isAllDone
                                  ? done.withValues(alpha: 0.5)
                                  : hx.domainTraining.withValues(alpha: 0.35),
                              width: 1,
                            ),
                          ),
                          child: Text(
                            '$completed/$target Done',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                              color: isAllDone
                                  ? context.hxSwap(done, (hx) => hx.onSurface)
                                  : open,
                            ),
                          ),
                        ),
                      const SizedBox(width: 4),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 28,
                          minHeight: 28,
                        ),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        tooltip: 'Add Mini Workout',
                        onPressed: () => _createMiniWorkout(context, ref),
                      ),
                    ],
                  ),
                ],
              );
            },
            orElse: () => Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(children: [mark, const SizedBox(width: 6), title]),
                IconButton(
                  icon: const Icon(Icons.add_rounded, size: 18),
                  onPressed: () => _createMiniWorkout(context, ref),
                ),
              ],
            ),
          ),

          const SizedBox(height: 8),

          // ── 2. Card Content / List ──
          todayAsync.when(
            data: (list) {
              if (list.isEmpty) {
                return _buildEmptyState(context, ref, hx);
              }

              final allDone = list.every((item) => item.doneForToday);
              final totalDoneReps = list.fold<int>(
                0,
                (sum, item) => sum + item.repsCompletedToday,
              );
              final totalDoneSets = list.fold<int>(
                0,
                (sum, item) => sum + item.completedToday,
              );

              return Flexible(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (allDone) ...[
                        MiniWorkoutAllDoneBanner(
                          totalReps: totalDoneReps,
                          totalSets: totalDoneSets,
                        ),
                        const SizedBox(height: 8),
                      ],
                      for (final item in list)
                        _buildRoutineRow(context, item, repo, hx),
                    ],
                  ),
                ),
              );
            },
            loading: () => const Center(
              child: Padding(
                padding: EdgeInsets.all(12),
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
            error: (e, _) => Text(
              'Error: $e',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        ],
      ),
    );
  }

  /// A row on the tile: the card colour by day. At night that is darker than
  /// the tile, so the row lifts off the tile's own colour instead.
  Color _rowFill(BuildContext context, HxColors hx) =>
      context.hxLook.tintedCards && hx.isDark
      ? Color.alphaBlend(
          hx.onSurface.withValues(alpha: 0.10),
          HxBlocks.of(context.hxLook.design, hx.brightness).training,
        )
      : hx.surfaceContainerLowest;

  Widget _buildRoutineRow(
    BuildContext context,
    MicroWorkoutStatus item,
    MicroWorkoutsRepository repo,
    HxColors hx,
  ) {
    final isDone = item.doneForToday;
    final done = context.hxSwap(const Color(0xFF10B981), (hx) => hx.success);
    // Sage rows are cards on the tile, so a wash goes over the card.
    final doneFill = context.hxSwap(
      done.withValues(alpha: 0.12),
      (hx) => Color.alphaBlend(
        done.withValues(alpha: 0.12),
        hx.isDark ? _rowFill(context, hx) : hx.surfaceContainer,
      ),
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: isDone ? doneFill : _rowFill(context, hx),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDone
              ? done.withValues(alpha: 0.35)
              : hx.outlineVariant.withValues(alpha: 0.3),
          width: isDone ? 1.4 : 1.0,
        ),
      ),
      child: Row(
        children: [
          // Exercise artwork or glyph
          if (item.exercise != null)
            GestureDetector(
              onTap: () => context.push(AppRoutes.microWorkouts),
              child: ExerciseArtwork(
                exercise: item.exercise!,
                size: 32,
                radius: 8,
              ),
            )
          else
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: hx.domainTraining.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Center(
                child: Icon(
                  Icons.fitness_center_rounded,
                  color: hx.domainTraining,
                  size: 16,
                ),
              ),
            ),

          const SizedBox(width: 8),

          // Title & Segmented Dots
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => context.push(AppRoutes.microWorkouts),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.microWorkout.name,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: hx.onSurface,
                      decoration: isDone ? TextDecoration.lineThrough : null,
                    ),
                    // Sage shows the whole name. An ellipsis with no
                    // maxLines would cut it at one line, so it has neither.
                    maxLines: context.hxLook.tintedCards ? null : 1,
                    overflow: context.hxLook.tintedCards
                        ? null
                        : TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 1),
                  Text(
                    '${item.microWorkout.targetReps} reps/round • ${item.completedToday}/${item.microWorkout.timesPerDay}',
                    style: TextStyle(
                      fontSize: 10,
                      // The grey is too dim on a lifted row's done wash.
                      color: context.hxLook.tintedCards && hx.isDark
                          ? hx.onSurface
                          : hx.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 4),
                  MiniWorkoutSegmentedProgress(
                    completed: item.completedToday,
                    total: item.microWorkout.timesPerDay,
                    dotSize: 7,
                    spacing: 4,
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(width: 6),

          // Completion Check Button with particles & bounce
          MiniWorkoutCheckButton(
            isDone: isDone,
            completedCount: item.completedToday,
            targetCount: item.microWorkout.timesPerDay,
            size: 30,
            // The row is the orange tile again, so the "+1" follows `open`.
            labelColor: context.hxSwap(
              context.hx.domainTraining,
              (hx) => hx.onSurface,
            ),
            onPressed: () {
              repo.logCompletion(item.microWorkout);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, WidgetRef ref, HxColors hx) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
      decoration: BoxDecoration(
        color: _rowFill(context, hx),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: hx.outlineVariant.withValues(alpha: 0.3)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.checklist_rtl_rounded, color: hx.domainTraining, size: 24),
          const SizedBox(height: 4),
          Text(
            'No mini workouts for today',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: hx.onSurface,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Add daily micro-habits to accumulate volume effortlessly.',
            style: TextStyle(fontSize: 11, color: hx.onSurfaceVariant),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _createMiniWorkout(context, ref),
            icon: const Icon(Icons.add_rounded, size: 15),
            label: const Text('Set Up Mini Habit'),
            style: OutlinedButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _createMiniWorkout(BuildContext context, WidgetRef ref) async {
    final results = await ExercisePickerSheet.show(context);
    if (results == null || results.isEmpty || !context.mounted) return;
    final exercise = results.first;

    final repsCtrl = TextEditingController(text: '20');
    final timesCtrl = TextEditingController(text: '3');
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text('Add Mini Workout: ${exercise.exercise.name}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: repsCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Target reps per round',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: timesCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Times per day'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, true),
            child: const Text('Create'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    final reps = int.tryParse(repsCtrl.text) ?? 20;
    final times = (int.tryParse(timesCtrl.text) ?? 1).clamp(1, 24);
    await ref
        .read(microWorkoutsRepositoryProvider)
        .create(
          name: '$reps ${exercise.exercise.name}',
          exerciseId: exercise.exercise.id,
          targetReps: reps,
          timesPerDay: times,
        );
    Haptics.success();
  }
}
