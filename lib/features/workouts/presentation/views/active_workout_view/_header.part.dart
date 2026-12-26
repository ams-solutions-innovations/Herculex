part of '../active_workout_view.dart';

extension on _ActiveWorkoutViewState {
  Widget _header(WorkoutSessionData session) {
    final theme = Theme.of(context);
    final repo = ref.watch(workoutsRepositoryProvider);
    final editFixedEndedAt = ref.watch(
      workoutEditControllerProvider.select((s) => s.fixedEndOf(session.id)),
    );
    final fixedEndedAt = widget.isEditMode
        ? (editFixedEndedAt ?? session.endedAt)
        : editFixedEndedAt;
    final liveStats =
        ref.watch(activeSessionStatsProvider(session.id)).valueOrNull ??
        const LiveWorkoutStats();
    final weightFormat = ref.watch(weightFormatProvider);
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
                  tooltip: 'Back to Dashboard',
                  onPressed: () {
                    if (ref.read(workoutInputFocusedProvider)) {
                      ref.read(workoutInputFocusedProvider.notifier).state =
                          false;
                    }
                    FocusScope.of(context).unfocus();
                    if (Navigator.of(context).canPop()) {
                      Navigator.of(context).pop();
                    } else {
                      ref.read(mainTabIndexProvider.notifier).state =
                          MainTab.home.index;
                    }
                  },
                ),
                const SizedBox(width: 2),
                Builder(
                  builder: (context) {
                    final headerExercises =
                        ref
                            .watch(sessionExercisesProvider(session.id))
                            .asData
                            ?.value ??
                        const [];
                    final headerCatalog = ref
                        .watch(exerciseCatalogSnapshotProvider)
                        .asData
                        ?.value;
                    final headerCatalogs = headerCatalog == null
                        ? const <ExerciseCatalogData>[]
                        : [
                            for (final we in headerExercises)
                              ?headerCatalog.find(we.exerciseId),
                          ];
                    final headerIcon = WorkoutIconGenerator.resolveSessionIcon(
                      storedIcon: session.icon,
                      sessionName: session.name,
                      exercises: headerCatalogs,
                    );
                    return Expanded(
                      child: GestureDetector(
                        onTap: () => _editWorkoutName(
                          context,
                          ref,
                          session,
                          resolvedIcon: headerIcon,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            WorkoutIconBadge(
                              icon: headerIcon,
                              size: 32,
                              fontSize: 17,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                (session.name != null &&
                                        session.name!.isNotEmpty)
                                    ? session.name!
                                    : (widget.isEditMode
                                          ? 'Edit Workout'
                                          : 'Workout in progress'),
                                style: theme.textTheme.displayMedium?.copyWith(
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Icon(
                              Icons.edit_outlined,
                              size: 16,
                              color: AppColors.primary,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
                if (!widget.isEditMode) ...[
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.group_add_outlined, size: 20),
                    tooltip: 'Gym Buddy',
                    onPressed: () => BuddyShareSheet.show(context),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.settings_outlined, size: 20),
                    tooltip: 'Workout settings',
                    onPressed: () => WorkoutSettingsSheet.show(context),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.fullscreen, size: 20),
                    tooltip: 'Dynamic mode',
                    onPressed: () =>
                        ref.read(dynamicWorkoutModeProvider.notifier).state =
                            true,
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close, size: 20),
                    tooltip: 'Cancel workout',
                    onPressed: () => _confirmCancel(context, ref),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            _ActiveWorkoutStatsBar(
              startedAt: session.startedAt,
              fixedEndedAt: fixedEndedAt,
              formatElapsed: _elapsed,
              totalSets: liveStats.totalSets,
              completedSets: liveStats.completedSets,
              tonnageText: weightFormat.formatTonnage(liveStats.totalTonnageKg),
              // Filling in a workout from the watch keeps the watch's number.
              calories:
                  (widget.isEditMode &&
                          (importSourceOf(session.notes)?.isHealth ?? false)
                      ? session.caloriesBurned
                      : null) ??
                  ref
                      .watch(workoutEnergyProvider(session.id))
                      .valueOrNull
                      ?.activeKcal,
              onEditDuration: () async {
                final currentDur = _resolvedEndedAt(
                  session.startedAt,
                  fixedEndedAt,
                ).difference(session.startedAt);
                final newMins = await DurationPickerDialog.show(
                  context,
                  initialMinutes: currentDur.inMinutes > 0
                      ? currentDur.inMinutes
                      : 45,
                );
                if (newMins != null && newMins > 0) {
                  final newEndedAt = session.startedAt.add(
                    Duration(minutes: newMins),
                  );
                  if (widget.isEditMode) {
                    await repo.closeReopenedSession(session.id, newEndedAt);
                  } else {
                    ref
                        .read(workoutEditControllerProvider.notifier)
                        .setEndOverride(session.id, newEndedAt);
                  }
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}
