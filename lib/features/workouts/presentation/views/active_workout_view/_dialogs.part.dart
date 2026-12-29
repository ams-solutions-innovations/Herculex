part of '../active_workout_view.dart';

extension on _ActiveWorkoutViewState {
  void _confirmCancel(BuildContext context, WidgetRef ref) {
    // Same disposal hazard as the finish flow: `endSession`, `deleteSession`
    // and `closeReopenedSession` all drop this session out of
    // `activeSessionProvider`, disposing this widget mid-handler. Everything
    // the handlers need is read up front, `widget` included.
    final sessionId = widget.session.id;
    final sessionUuid = widget.session.sessionUuid;
    final editState = ref.read(workoutEditControllerProvider);
    final edits = ref.read(workoutEditControllerProvider.notifier);
    final repo = ref.read(workoutsRepositoryProvider);
    final wearSync = ref.read(wearWorkoutSyncServiceProvider);

    if (editState.isReopened(sessionId)) {
      final endedAt = editState.fixedEndOf(sessionId)!;
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Done editing?'),
          // Set edits are written as they are made, so there is nothing to
          // throw away here; a "Discard edits" button used to imply otherwise
          // and only restored the end time.
          content: const Text(
            'Your changes to this workout are saved as you make them.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Keep editing'),
            ),
            FilledButton(
              onPressed: () async {
                // Pop before the write, not after: the write disposes this
                // screen, taking `ctx` with it.
                Navigator.pop(ctx);
                await repo.closeReopenedSession(sessionId, endedAt);
                edits.clear(sessionId);
              },
              child: const Text('Done'),
            ),
          ],
        ),
      );
      return;
    }

    showDialog<void>(
      context: context,
      builder: (ctx) => _WorkoutDialog(
        title: 'Close active workout?',
        icon: Icons.fitness_center_rounded,
        children: [
          Text(
            'Keep this workout in your history or discard it permanently.',
            style: Theme.of(
              ctx,
            ).textTheme.bodyMedium?.copyWith(color: ctx.hx.onSurfaceVariant),
          ),
          const SizedBox(height: HxSpace.x5),
          HxDialogButton(
            label: 'Keep Workout',
            icon: Icons.check_rounded,
            onPressed: () async {
              Navigator.pop(ctx);
              // Honours a duration the user picked, as Finish does.
              await repo.endSession(
                sessionId,
                endedAt: editState.endOverrides[sessionId],
              );
              edits.clear(sessionId);
              wearSync.notifySessionEnded(sessionUuid);
            },
          ),
          const SizedBox(height: HxSpace.x3),
          HxDialogButton(
            label: 'Discard Workout',
            icon: Icons.delete_outline_rounded,
            tone: HxDialogTone.danger,
            onPressed: () async {
              Navigator.pop(ctx);
              await repo.deleteSession(sessionId);
              edits.clear(sessionId);
              wearSync.notifySessionEnded(sessionUuid);
            },
          ),
          const SizedBox(height: HxSpace.x3),
          HxDialogButton(
            label: 'Cancel',
            tone: HxDialogTone.quiet,
            onPressed: () => Navigator.pop(ctx),
          ),
        ],
      ),
    );
  }

  // Takes neither `context` nor `ref`: both are already fields on this State,
  // and shadowing `State.context` with a parameter defeats the analyzer's
  // async-gap checking — which is precisely the class of bug this routine had.
  Future<void> _showFinishSummary(WorkoutSessionData session) async {
    final fixedEndedAt = ref
        .read(workoutEditControllerProvider)
        .fixedEndOf(session.id);
    final repo = ref.read(workoutsRepositoryProvider);
    final scheduledContext = await repo.getScheduledSessionContext(session.id);
    if (!mounted) return;
    final isPreparedProgram = scheduledContext?.isPreparedProgram ?? false;

    final sessionExercises =
        ref.read(sessionExercisesProvider(session.id)).asData?.value ?? [];
    final catalogSnapshot = ref
        .read(exerciseCatalogSnapshotProvider)
        .asData
        ?.value;
    final exercises = (sessionExercises.isNotEmpty && catalogSnapshot != null)
        ? sessionExercises
              .map((we) => catalogSnapshot.find(we.exerciseId))
              .whereType<ExerciseCatalogData>()
              .toList()
        : await repo.getExercisesForSession(session.id);

    String defaultWorkoutName = session.name?.trim() ?? '';
    final hasGenericName =
        defaultWorkoutName.isEmpty ||
        defaultWorkoutName == 'Awesome Workout' ||
        defaultWorkoutName == 'Workout';
    if (isPreparedProgram) {
      if (hasGenericName) {
        defaultWorkoutName =
            scheduledContext?.canonicalName?.trim().isNotEmpty == true
            ? scheduledContext!.canonicalName!.trim()
            : (defaultWorkoutName.isNotEmpty ? defaultWorkoutName : 'Workout');
      }
    } else if (defaultWorkoutName.isEmpty ||
        defaultWorkoutName == 'Awesome Workout') {
      defaultWorkoutName = WorkoutNameGenerator.generate(exercises);
    }

    var selectedIcon =
        WorkoutIconGenerator.normalizeIcon(session.icon) ??
        WorkoutIconGenerator.normalizeIcon(scheduledContext?.icon) ??
        WorkoutIconGenerator.fromExercises(
          exercises,
          fallbackName: defaultWorkoutName,
        );

    // After the `getExercisesForSession` await above — creating the controller
    // before the bail-out leaked one on every early return.
    if (!mounted) return;

    final nameCtrl = TextEditingController(text: defaultWorkoutName);

    // Resolved before the dialog opens, and re-resolved nowhere: `endSession`
    // disposes this widget (see FinishWorkoutAction's doc comment), so a
    // `ref.read` after that await throws.
    final finish = FinishWorkoutAction.resolve(ref);
    final adaptation = ref.read(weeklyAdaptationRepositoryProvider);
    // The app-level navigator outlives this screen; `context` does not.
    final rootNavigator = Navigator.of(context, rootNavigator: true);

    // Dialog-local, deliberately not a `ref.watch` on the StateProvider: this
    // builder outlives the widget whose `ref` it would capture, and a
    // `ref.watch` from a disposed element throws *during build* — the red
    // screen this whole routine used to produce.
    DateTime? currentEndedAt = fixedEndedAt;

    // Dialog-local too. Saving takes a moment, so the dialog shows progress
    // and ignores further taps instead of looking frozen.
    var isFinishing = false;

    Future<void> completeFinish(
      BuildContext ctx,
      StateSetter setStateDialog, {
      required bool saveTemplate,
    }) async {
      if (isFinishing) return;
      setStateDialog(() => isFinishing = true);

      final name = nameCtrl.text.trim();
      final finalName = isPreparedProgram
          ? defaultWorkoutName
          : (name.isEmpty ? defaultWorkoutName : name);
      final finalEndedAt = currentEndedAt;

      try {
        if (saveTemplate) {
          await ref
              .read(templatesRepositoryProvider)
              .saveSessionAsTemplate(session.id, finalName, icon: selectedIcon);
        }
        if (!ctx.mounted) return;
        await askReasonForSkippedProgramSets(ctx, ref, session.id);
        await finish.run(
          session: session,
          name: isPreparedProgram ? null : finalName,
          icon: selectedIcon,
          endedAt: finalEndedAt,
        );
      } catch (error, stack) {
        debugPrint('Failed to finish workout: $error\n$stack');
        if (ctx.mounted) {
          setStateDialog(() => isFinishing = false);
          AppNotice.show(
            ctx,
            'Could not finish the workout. Please try again.',
            kind: AppNoticeKind.error,
          );
        }
        return;
      }

      final proposal = await adaptation.proposeForIncompleteSession(session.id);

      if (!ctx.mounted) return;
      Navigator.pop(ctx);

      if (!rootNavigator.mounted) return;
      if (proposal != null) {
        await showWeeklyAdaptationSheet(
          rootNavigator.context,
          repository: adaptation,
          proposal: proposal,
          skipOnDecline: false,
        );
      }
      if (!rootNavigator.mounted) return;
      await WorkoutFinishView.show(rootNavigator.context, session.id);
    }

    ModalRoute<void>? dialogRoute;

    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setStateDialog) {
            dialogRoute ??= ModalRoute.of(ctx);
            final text = Theme.of(ctx).textTheme;
            return _WorkoutDialog(
              title: 'Finish Workout',
              icon: Icons.flag_rounded,
              children: [
                Text('Workout icon', style: text.labelLarge),
                const SizedBox(height: HxSpace.x2),
                IgnorePointer(
                  ignoring: isFinishing,
                  child: WorkoutIconQuickStrip(
                    selectedIcon: selectedIcon,
                    onSelected: (icon) =>
                        setStateDialog(() => selectedIcon = icon),
                  ),
                ),
                const SizedBox(height: HxSpace.x5),
                if (isPreparedProgram) ...[
                  Text('Program workout', style: text.labelLarge),
                  const SizedBox(height: HxSpace.x1),
                  Text(
                    defaultWorkoutName,
                    style: text.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: HxSpace.x1),
                  Text(
                    'Prepared program names stay unchanged.',
                    style: text.bodySmall?.copyWith(
                      color: ctx.hx.onSurfaceVariant,
                    ),
                  ),
                ] else
                  TextField(
                    controller: nameCtrl,
                    readOnly: isFinishing,
                    decoration: InputDecoration(
                      labelText: 'Workout name',
                      border: OutlineInputBorder(borderRadius: HxRadius.mdAll),
                    ),
                  ),
                const SizedBox(height: HxSpace.x3),
                Row(
                  children: [
                    Icon(
                      Icons.timer_outlined,
                      size: 20,
                      color: ctx.hx.onSurfaceVariant,
                    ),
                    const SizedBox(width: HxSpace.x2),
                    Expanded(
                      child: Text(
                        'Duration: ${_elapsed(session.startedAt, fixedEndedAt: currentEndedAt)}',
                        style: text.bodyMedium,
                      ),
                    ),
                    TextButton(
                      onPressed: isFinishing
                          ? null
                          : () async {
                              final currentDur = _resolvedEndedAt(
                                session.startedAt,
                                currentEndedAt,
                              ).difference(session.startedAt);
                              // `ctx`, not this view's context: the dialog
                              // outlives the view once the workout is finished.
                              final newMins = await DurationPickerDialog.show(
                                ctx,
                                initialMinutes: currentDur.inMinutes > 0
                                    ? currentDur.inMinutes
                                    : 45,
                              );
                              if (newMins != null &&
                                  newMins > 0 &&
                                  ctx.mounted) {
                                setStateDialog(() {
                                  currentEndedAt = session.startedAt.add(
                                    Duration(minutes: newMins),
                                  );
                                });
                              }
                            },
                      child: const Text('Change'),
                    ),
                  ],
                ),
                // Asked here, before the workout is closed: what was added
                // on either device may belong in the routine.
                RoutineKeepCard(
                  sessionId: session.id,
                  padding: const EdgeInsets.only(top: HxSpace.x3),
                ),
                const SizedBox(height: HxSpace.x4),
                HxDialogButton(
                  label: 'Finish',
                  icon: Icons.check_rounded,
                  busy: isFinishing,
                  onPressed: isFinishing
                      ? null
                      : () => completeFinish(
                          ctx,
                          setStateDialog,
                          saveTemplate: false,
                        ),
                ),
                const SizedBox(height: HxSpace.x3),
                HxDialogButton(
                  label: 'Save as template',
                  icon: Icons.bookmark_add_outlined,
                  tone: HxDialogTone.quiet,
                  onPressed: isFinishing
                      ? null
                      : () => completeFinish(
                          ctx,
                          setStateDialog,
                          saveTemplate: true,
                        ),
                ),
                const SizedBox(height: HxSpace.x3),
                HxDialogButton(
                  label: 'Resume',
                  tone: HxDialogTone.quiet,
                  onPressed: isFinishing ? null : () => Navigator.pop(ctx),
                ),
              ],
            );
          },
        ),
      );
    } finally {
      // `showDialog` completes when the dialog is popped, but its TextField is
      // still being built while it animates out.
      final closed = dialogRoute?.completed;
      if (closed == null) {
        nameCtrl.dispose();
      } else {
        unawaited(closed.whenComplete(nameCtrl.dispose));
      }
    }
  }

  void _editWorkoutName(
    BuildContext context,
    WidgetRef ref,
    WorkoutSessionData session, {
    required String resolvedIcon,
  }) {
    final controller = TextEditingController(text: session.name ?? '');
    var selectedIcon = resolvedIcon;
    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateDialog) => AlertDialog(
          title: const Text('Edit Workout'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              WorkoutIconQuickStrip(
                selectedIcon: selectedIcon,
                onSelected: (icon) => setStateDialog(() => selectedIcon = icon),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: controller,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'Workout name (e.g. Chest & Triceps)',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                final repo = ref.read(workoutsRepositoryProvider);
                final newName = controller.text.trim();
                if (newName.isNotEmpty) {
                  await repo.updateSessionName(session.id, newName);
                }
                await repo.updateSessionIcon(session.id, selectedIcon);
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}

/// A scrollable card so the keyboard and larger text never hide the actions.
class _WorkoutDialog extends StatelessWidget {
  const _WorkoutDialog({
    required this.title,
    required this.icon,
    required this.children,
  });

  final String title;
  final IconData icon;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.all(HxSpace.x4),
      constraints: const BoxConstraints(maxWidth: 420),
      child: HxCard(
        fill: hx.surfaceContainer,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(icon, color: hx.domainTraining),
                  const SizedBox(width: HxSpace.x3),
                  Expanded(
                    child: Text(
                      title,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: HxSpace.x4),
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}
