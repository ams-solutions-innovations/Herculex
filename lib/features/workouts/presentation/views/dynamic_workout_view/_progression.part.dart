part of '../dynamic_workout_view.dart';

/// Which exercises still have unfinished sets.
Map<int, bool> _openSets(Map<int, List<SetEntryData>> sets) =>
    sets.map((id, rows) => MapEntry(id, rows.any((s) => !s.isCompleted)));

Future<Map<int, List<SetEntryData>>> _readSets(
  WidgetRef ref,
  List<WorkoutExerciseData> exercises,
) async {
  final repo = ref.read(workoutsRepositoryProvider);
  return {
    for (final we in exercises)
      we.id: await repo.watchSetsForWorkoutExercise(we.id).first,
  };
}

/// Where a workout already under way goes on; null when every set is done.
int? _currentIndex(
  List<WorkoutExerciseData> exercises,
  Map<int, List<SetEntryData>> sets, {
  required bool supersetAutoScroll,
}) => !_openSets(sets).containsValue(true)
    ? null
    : currentExerciseIndexFor(
        [for (final we in exercises) sets[we.id] ?? const []],
        supersetGroups: supersetAutoScroll
            ? [for (final we in exercises) we.supersetGroup]
            : null,
      );

/// Where to go after a set of [current] is completed, given which exercises
/// still have [open] sets: the session index of the next set's exercise, and
/// the done step to show first, if any. The choice itself is
/// [nextExerciseIndex]; [supersetAutoScroll] is Settings → Workouts →
/// Superset auto-scroll.
(int?, _Done?) _nextStep(
  List<WorkoutExerciseData> exercises,
  WorkoutExerciseData current,
  Map<int, bool> open, {
  required bool supersetAutoScroll,
}) {
  ExerciseSlot slot(WorkoutExerciseData e) =>
      ExerciseSlot(id: e.id, supersetGroup: e.supersetGroup);
  final slots = [for (final e in exercises) slot(e)];
  final nextIdx = nextExerciseIndex(
    slots,
    slot(current),
    open,
    supersetAutoScroll: supersetAutoScroll,
  );
  if (nextIdx == null) return (null, _Done(_DoneStage.workout, current.id));
  final finishedHere = exerciseFinishedHere(
    slots,
    slot(current),
    nextIndex: nextIdx,
    currentHasOpenSets: open[current.id] == true,
    supersetAutoScroll: supersetAutoScroll,
  );
  return (
    nextIdx,
    finishedHere
        ? _Done(_DoneStage.exercise, current.id, nextIndex: nextIdx)
        : null,
  );
}

/// Asks for the effort of [targetSet] and saves it; a cleared answer removes
/// the logged RPE, a skipped one leaves it alone.
Future<void> _promptRpe(
  BuildContext context,
  WidgetRef ref, {
  required SetEntryData targetSet,
  required String exerciseName,
  required String setLabel,
}) async {
  final weightFmt = ref.read(weightFormatProvider);
  final performanceSubtitle = targetSet.weightKg > 0
      ? '${weightFmt.format(targetSet.weightKg)} × ${targetSet.reps} reps'
      : (targetSet.reps > 0 ? '${targetSet.reps} reps' : null);

  final target = ref
      .read(workoutTargetsProvider(targetSet.workoutExerciseId))
      .valueOrNull?[targetSet.id];
  final defaultRpeX10 =
      targetSet.rpeX10 ?? targetSet.plannedRpeX10 ?? target?.rpeX10;

  final chosenRpe = await FullScreenRpePicker.show(
    context,
    exerciseName: exerciseName,
    setLabel: setLabel,
    performanceSubtitle: performanceSubtitle,
    initialRpeX10: defaultRpeX10,
  );

  if (chosenRpe != null && context.mounted) {
    await ref
        .read(workoutsRepositoryProvider)
        .updateSet(
          setId: targetSet.id,
          rpeX10: chosenRpe < 0 ? null : chosenRpe,
        );
  }
}

/// `Set 2` / `Set 2 of 4` / `Warm-up 1` for the set at [index] of [sets].
String _setLabel(List<SetEntryData> sets, int index, {bool withTotal = false}) {
  if (index < 0 || index >= sets.length) return 'Set ${index + 1}';
  final n = numberSets(sets)[index];
  if (n.isWarmup) return 'Warm-up ${n.ordinal}';
  return withTotal ? 'Set ${n.ordinal} of ${n.ofKind}' : 'Set ${n.ordinal}';
}

class _EmptyWorkout extends StatelessWidget {
  const _EmptyWorkout({required this.onExit});

  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
            child: Row(
              children: [
                WorkoutCircleButton(
                  icon: Icons.close_fullscreen_rounded,
                  tooltip: 'Classic mode',
                  onTap: onExit,
                ),
                const Spacer(),
              ],
            ),
          ),
          Expanded(
            child: Center(
              child: Text(
                'Add exercises in Classic mode',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
