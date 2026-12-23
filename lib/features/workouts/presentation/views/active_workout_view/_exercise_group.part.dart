part of '../active_workout_view.dart';

/// Renders one unit of the exercise list — a single exercise, or (when
/// [members] has more than one row) a whole superset group. Every member's
/// handle opens [ReorderExercisesSheet], where the group moves as one.
class _ExerciseGroupTile extends ConsumerWidget {
  final List<WorkoutExerciseData> members;
  final VoidCallback onReorder;
  final List<ExerciseCatalogData> catalogExercises;
  final ExerciseCatalogData Function(int exerciseId) placeholderExercise;
  final Widget Function(
    WorkoutExerciseData workoutExercise,
    ExerciseCatalogData exercise,
    Widget dragHandle,
  )
  cardBuilder;

  const _ExerciseGroupTile({
    super.key,
    required this.members,
    required this.onReorder,
    required this.catalogExercises,
    required this.placeholderExercise,
    required this.cardBuilder,
  });

  ExerciseCatalogData _exerciseFor(WorkoutExerciseData we) {
    return catalogExercises.firstWhere(
      (e) => e.id == we.exerciseId,
      orElse: () => placeholderExercise(we.exerciseId),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isLinked = members.length > 1;
    final groupCount = members.length;
    final label = groupCount == 2
        ? 'SUPERSET'
        : (groupCount == 3 ? 'TRI-SET' : 'GIANT SET');
    final tooltipMsg = groupCount == 2
        ? 'Superset'
        : (groupCount == 3 ? 'Tri-Set' : 'Giant Set');

    final dragHandle = Tooltip(
      message: 'Reorder exercises',
      child: GestureDetector(
        onTap: onReorder,
        onLongPress: () {
          Haptics.medium();
          onReorder();
        },
        child: Container(
          width: 32,
          height: 32,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.surfaceContainer,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: AppColors.outlineVariant.withValues(alpha: 0.6),
            ),
          ),
          child: Icon(
            Icons.drag_indicator,
            size: 20,
            color: AppColors.secondary,
          ),
        ),
      ),
    );

    // Calculate circuit metrics
    CircuitPerformanceStats stats = CircuitPerformanceStats.empty;
    if (isLinked) {
      final setsByExercise = <int, List<SetEntryData>>{};
      for (final gr in members) {
        final setsAsync = ref.watch(workoutExerciseSetsProvider(gr.id));
        setsByExercise[gr.id] = setsAsync.asData?.value ?? [];
      }
      stats = calculateCircuitStats(
        exercises: members,
        setsByExerciseId: setsByExercise,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var j = 0; j < members.length; j++)
          _buildMember(
            context: context,
            member: members[j],
            memberIndex: j,
            isLinked: isLinked,
            isFirst: j == 0,
            isLast: j == members.length - 1,
            label: label,
            tooltipMsg: tooltipMsg,
            stats: stats,
            dragHandle: dragHandle,
          ),
      ],
    );
  }

  Widget _buildMember({
    required BuildContext context,
    required WorkoutExerciseData member,
    required int memberIndex,
    required bool isLinked,
    required bool isFirst,
    required bool isLast,
    required String label,
    required String tooltipMsg,
    required CircuitPerformanceStats stats,
    required Widget dragHandle,
  }) {
    final exercise = _exerciseFor(member);
    return Stack(
      children: [
        if (isLinked)
          Positioned(
            left: 20,
            top: isFirst ? 42 : 0,
            bottom: isLast ? 34 : 0,
            child: Container(width: 3, color: AppColors.primary),
          ),
        if (isLinked)
          Positioned(
            left: 12,
            top: isFirst ? 48 : 27,
            child: Tooltip(
              message: tooltipMsg,
              child: Container(
                width: 19,
                height: 19,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: AppColors.surfaceContainerLowest,
                    width: 2,
                  ),
                ),
                child: Text(
                  '${memberIndex + 1}',
                  style: TextStyle(
                    color: context.hxSwap(Colors.white, (hx) => hx.onPrimary),
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
        Padding(
          padding: EdgeInsets.only(left: isLinked ? 18 : 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (isLinked && isFirst)
                Container(
                  margin: const EdgeInsets.fromLTRB(16, 8, 16, 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primaryContainer.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppColors.primary.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.repeat_rounded,
                        size: 16,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        label,
                        style: TextStyle(
                          color: AppColors.primary,
                          fontWeight: FontWeight.bold,
                          fontSize: 11,
                          letterSpacing: 1,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        'Rounds: ${stats.completedRounds}/${stats.totalPlannedRounds}',
                        style: TextStyle(
                          color: AppColors.onSurface,
                          fontWeight: FontWeight.w600,
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        width: 1,
                        height: 12,
                        color: AppColors.outlineVariant,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'Avg Rest: ${stats.formattedAvgRest}',
                        style: TextStyle(
                          color: AppColors.secondary,
                          fontWeight: FontWeight.w600,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              cardBuilder(member, exercise, dragHandle),
            ],
          ),
        ),
      ],
    );
  }
}
