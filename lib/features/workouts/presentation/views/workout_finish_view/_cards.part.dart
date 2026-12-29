part of '../workout_finish_view.dart';

class _FinishHeader extends StatelessWidget {
  final SessionSummary summary;
  final AnimationController intro;
  final VoidCallback onPickIcon;

  const _FinishHeader({
    required this.summary,
    required this.intro,
    required this.onPickIcon,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        if (context.hxLook.showsDoodles)
          _FinishFigure(controller: intro)
        else
          _Burst(controller: intro),
        const SizedBox(height: 14),
        Text(
          'Workout complete',
          textAlign: TextAlign.center,
          style: theme.textTheme.displayLarge?.copyWith(letterSpacing: -0.8),
        ),
        const SizedBox(height: 10),
        WorkoutIconBadge(
          icon: summary.icon,
          size: 48,
          fontSize: 24,
          showEditHint: true,
          tooltip: 'Change workout icon',
          onTap: onPickIcon,
        ),
        const SizedBox(height: 8),
        Text(
          '${summary.name} · ${DateFormat('EEEE, d MMMM').format(summary.startedAt)}',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: context.hx.secondary,
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

/// The figure with raised arms: it pops in and six dots fly out, once.
class _FinishFigure extends StatelessWidget {
  const _FinishFigure({required this.controller});

  final AnimationController controller;

  @override
  Widget build(BuildContext context) {
    const figure = HxDoodle(HxDoodleId.finished, size: 116);
    return SizedBox(
      width: 150,
      height: 150,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const HxBurst(play: true, wait: Duration(milliseconds: 300)),
          Center(
            child: HxMotion.isReduced(context)
                ? figure
                : ScaleTransition(
                    scale: CurvedAnimation(
                      parent: controller,
                      curve: const Interval(0, 0.45, curve: Curves.elasticOut),
                    ),
                    child: figure,
                  ),
          ),
        ],
      ),
    );
  }
}

/// Expanding ring + check mark that plays once when the screen opens.
class _Burst extends StatelessWidget {
  final AnimationController controller;
  const _Burst({required this.controller});

  @override
  Widget build(BuildContext context) {
    final pop = CurvedAnimation(
      parent: controller,
      curve: const Interval(0, 0.45, curve: Curves.elasticOut),
    );
    final ripple = CurvedAnimation(
      parent: controller,
      curve: const Interval(0.05, 0.65, curve: Curves.easeOutCubic),
    );

    return RepaintBoundary(
      child: SizedBox(
        width: 104,
        height: 104,
        child: AnimatedBuilder(
          animation: controller,
          builder: (_, _) => Stack(
            alignment: Alignment.center,
            children: [
              for (final delay in const [0.0, 0.15])
                Opacity(
                  opacity:
                      (1 - ((ripple.value - delay).clamp(0.0, 1.0))).clamp(
                        0.0,
                        1.0,
                      ) *
                      0.35,
                  child: Container(
                    width: 72 + 32 * (ripple.value - delay).clamp(0.0, 1.0),
                    height: 72 + 32 * (ripple.value - delay).clamp(0.0, 1.0),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: context.hx.primary, width: 2),
                    ),
                  ),
                ),
              Transform.scale(
                scale: pop.value.clamp(0.0, 1.4),
                child: Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [context.hx.primary, context.hx.success],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: context.hx.primary.withValues(alpha: 0.45),
                        blurRadius: 40,
                        offset: const Offset(0, 12),
                      ),
                    ],
                  ),
                  child: Icon(
                    Icons.check_rounded,
                    color: context.hxSwap(Colors.white, (hx) => hx.onPrimary),
                    size: 40,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Circuit Summary Section ────────────────────────────────────────────────

/// The circuits of this workout, when it had any.
class _CircuitsSummarySection extends ConsumerWidget {
  const _CircuitsSummarySection({required this.sessionId});

  final int sessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final exercises =
        ref.watch(sessionExercisesProvider(sessionId)).valueOrNull ??
        const <WorkoutExerciseData>[];
    final groups = <int, List<WorkoutExerciseData>>{};
    for (final ex in exercises) {
      if (ex.supersetGroup != null) {
        groups.putIfAbsent(ex.supersetGroup!, () => []).add(ex);
      }
    }
    final circuitGroups = groups.values.where((g) => g.length >= 2).toList();
    if (circuitGroups.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: _CircuitsSummaryCard(
        sessionId: sessionId,
        circuitGroups: circuitGroups,
      ),
    );
  }
}

class _CircuitsSummaryCard extends StatelessWidget {
  final int sessionId;
  final List<List<WorkoutExerciseData>> circuitGroups;

  const _CircuitsSummaryCard({
    required this.sessionId,
    required this.circuitGroups,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      width: 320,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppColors.outlineVariant.withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.repeat_rounded, size: 16, color: AppColors.primary),
              const SizedBox(width: 8),
              Text(
                'CIRCUITS PERFORMANCE',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: AppColors.secondary,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.1,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (int i = 0; i < circuitGroups.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            _CircuitSummaryTile(index: i + 1, exercises: circuitGroups[i]),
          ],
        ],
      ),
    );
  }
}

class _CircuitSummaryTile extends ConsumerWidget {
  final int index;
  final List<WorkoutExerciseData> exercises;

  const _CircuitSummaryTile({required this.index, required this.exercises});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sortedExercises = List<WorkoutExerciseData>.from(exercises)
      ..sort((a, b) => a.orderIndex.compareTo(b.orderIndex));

    final setsByEx = <int, List<SetEntryData>>{};
    for (final ex in sortedExercises) {
      final setsAsync = ref.watch(workoutExerciseSetsProvider(ex.id));
      setsByEx[ex.id] = setsAsync.asData?.value ?? [];
    }

    final stats = calculateCircuitStats(
      exercises: sortedExercises,
      setsByExerciseId: setsByEx,
    );

    final isCircuit = sortedExercises.length >= 3;
    final label = isCircuit ? 'Circuit $index' : 'Superset $index';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.outlineVariant.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  label.toUpperCase(),
                  style: TextStyle(
                    color: AppColors.primary,
                    fontWeight: FontWeight.bold,
                    fontSize: 10,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${sortedExercises.length} exercises',
                style: TextStyle(color: AppColors.secondary, fontSize: 11),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'COMPLETED ROUNDS',
                      style: TextStyle(
                        color: AppColors.secondary,
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${stats.completedRounds} / ${stats.totalPlannedRounds}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
              Container(width: 1, height: 24, color: AppColors.outlineVariant),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'AVG REST BETWEEN',
                      style: TextStyle(
                        color: AppColors.secondary,
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      stats.formattedAvgRest,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
