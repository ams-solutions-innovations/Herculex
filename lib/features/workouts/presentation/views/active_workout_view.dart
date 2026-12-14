import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/core/utils/units.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/components/hx_nav_bar.dart';
import 'package:herculex/design_system/components/keyboard_obstruction_scope.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/theme/haptics.dart';
import 'package:herculex/features/buddy/application/buddy_providers.dart';
import 'package:herculex/features/buddy/domain/buddy_scope.dart';
import 'package:herculex/features/buddy/presentation/buddy_presence_bar.dart';
import 'package:herculex/features/buddy/presentation/buddy_share_sheet.dart';
import 'package:herculex/features/programs/application/programs_providers.dart';
import 'package:herculex/features/programs/presentation/sheets/weekly_adaptation_sheet.dart';
import 'package:herculex/features/shell/main_scaffold.dart';
import 'package:herculex/features/workout_report/presentation/report_context_sheet.dart';
import 'package:herculex/features/workouts/application/circuits_providers.dart';
import 'package:herculex/features/workouts/application/finish_workout_action.dart';
import 'package:herculex/features/workouts/application/workout_edit_controller.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/features/workouts/domain/circuit_stats.dart';
import 'package:herculex/features/workouts/domain/workout_icon_generator.dart';
import 'package:herculex/features/workouts/domain/workout_name_generator.dart';
import 'package:herculex/features/workouts/presentation/dialogs/duration_picker_dialog.dart';
import 'package:herculex/features/workouts/presentation/sheets/equipment_variant_sheet.dart';
import 'package:herculex/features/workouts/presentation/sheets/exercise_picker_sheet.dart';
import 'package:herculex/features/workouts/presentation/sheets/reorder_exercises_sheet.dart';
import 'package:herculex/features/workouts/presentation/sheets/workout_settings_sheet.dart';
import 'package:herculex/features/workouts/presentation/views/dynamic_workout_view.dart';
import 'package:herculex/features/workouts/presentation/views/workout_finish_view.dart';
import 'package:herculex/features/workouts/presentation/widgets/active_exercise_card.dart';
import 'package:herculex/features/workouts/presentation/widgets/rest_timer_banner.dart';
import 'package:herculex/features/workouts/presentation/widgets/workout_icon_badge.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

class ActiveWorkoutView extends ConsumerStatefulWidget {
  final WorkoutSessionData session;
  final bool isEditMode;
  const ActiveWorkoutView({
    super.key,
    required this.session,
    this.isEditMode = false,
  });

  @override
  ConsumerState<ActiveWorkoutView> createState() => _ActiveWorkoutViewState();
}

class _ActiveWorkoutViewState extends ConsumerState<ActiveWorkoutView>
    with WidgetsBindingObserver {
  final Map<int, FocusNode> _firstSetFocusNodes = {};

  /// Keyboard inset seen by the previous [didChangeMetrics] call.
  double _lastBottomInset = 0;

  /// Buckets [rows] into superset groups, preserving first-appearance order
  /// so a linked group always drags — and lands — as one unit.
  List<List<WorkoutExerciseData>> _groupRows(List<WorkoutExerciseData> rows) {
    final groups = <List<WorkoutExerciseData>>[];
    final indexByGroupId = <int, int>{};
    for (final row in rows) {
      final groupId = row.supersetGroup;
      if (groupId == null) {
        groups.add([row]);
        continue;
      }
      final existingIndex = indexByGroupId[groupId];
      if (existingIndex == null) {
        indexByGroupId[groupId] = groups.length;
        groups.add([row]);
      } else {
        groups[existingIndex].add(row);
      }
    }
    return groups;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Enable wakelock if the user preference is on (default: true).
    if (!widget.isEditMode) {
      _applyWakelock();
    }
  }

  void _applyWakelock() {
    final keepAwake = ref.read(keepAwakeProvider);
    WakelockPlus.toggle(enable: keepAwake);
  }

  @override
  void activate() {
    super.activate();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void deactivate() {
    // Finishing a workout removes this view while the Finish dialog (and its
    // keyboard) is still closing. Metrics callbacks from that keyboard must
    // not reach a view that is leaving the tree: `didChangeMetrics` looks up
    // `View.of(context)` and calls setState.
    WidgetsBinding.instance.removeObserver(this);
    if (ref.read(workoutInputFocusedProvider)) {
      // Deferred: the shell watches this flag, and the tree is locked while
      // elements deactivate — a synchronous write would schedule a rebuild
      // mid-teardown.
      final focused = ref.read(workoutInputFocusedProvider.notifier);
      Future.microtask(() => focused.state = false);
    }
    super.deactivate();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    // Always release the wakelock when leaving the workout screen.
    if (!widget.isEditMode) {
      WakelockPlus.disable();
    }
    for (final node in _firstSetFocusNodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  @override
  void didChangeMetrics() {
    // Scaffold removes the bottom MediaQuery inset from its body while it
    // resizes. Listening to platform metrics keeps this floating bar in sync
    // with the actual keyboard instead.
    if (!mounted) return;
    final bottomInset = View.of(context).viewInsets.bottom;
    // Only a keyboard that was up and has now gone counts as "closed". The
    // first metrics event after tapping a field still reports a zero inset
    // (the keyboard has not started animating in yet); treating that as a
    // close used to unfocus the field the instant it was tapped.
    final keyboardJustClosed = _lastBottomInset > 0 && bottomInset == 0;
    _lastBottomInset = bottomInset;
    if (keyboardJustClosed && ref.read(workoutInputFocusedProvider)) {
      ref.read(workoutInputFocusedProvider.notifier).state = false;
      FocusManager.instance.primaryFocus?.unfocus();
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.isEditMode
        ? (ref.watch(workoutSessionProvider(widget.session.id)).valueOrNull ??
              widget.session)
        : widget.session;
    final theme = Theme.of(context);
    final editFixedEndedAt = ref.watch(
      workoutEditControllerProvider.select((s) => s.fixedEndOf(session.id)),
    );
    final fixedEndedAt = widget.isEditMode
        ? (editFixedEndedAt ?? session.endedAt)
        : editFixedEndedAt;
    final sessionExercises = ref.watch(sessionExercisesProvider(session.id));
    final liveStats =
        ref.watch(activeSessionStatsProvider(session.id)).valueOrNull ??
        const LiveWorkoutStats();
    final weightFormat = ref.watch(weightFormatProvider);
    final catalog = ref.watch(
      exerciseCatalogProvider(const ExerciseCatalogFilter()),
    );
    final repo = ref.watch(workoutsRepositoryProvider);
    final buddyState = ref.watch(buddySessionControllerProvider);
    final buddySender = buddyState.isSharing
        ? ref.watch(
            buddyChoreographySenderProvider((
              buddySessionId: buddyState.buddySessionId!,
              localWorkoutSessionId: session.id,
            )),
          )
        : null;

    // One-tap switch between Classic and Dynamic full-screen mode (§14).
    if (!widget.isEditMode && ref.watch(dynamicWorkoutModeProvider)) {
      return DynamicWorkoutView(session: session);
    }
    final inputFocused = ref.watch(workoutInputFocusedProvider);
    final keyboardOpen = _keyboardOpen(context) || inputFocused;
    // Floating action bar sits above the nav bar and overlays the list.
    return Stack(
      children: [
        // ── Main scrollable column ──────────────────────────────────────
        GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () {
            if (ref.read(workoutInputFocusedProvider)) {
              ref.read(workoutInputFocusedProvider.notifier).state = false;
            }
            FocusScope.of(context).unfocus();
          },
          child: Column(
            children: [
              // Top SafeArea so the header clears the status bar / notch.
              SafeArea(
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
                            icon: const Icon(
                              Icons.arrow_back_ios_new_rounded,
                              size: 18,
                            ),
                            tooltip: 'Back to Dashboard',
                            onPressed: () {
                              if (ref.read(workoutInputFocusedProvider)) {
                                ref
                                        .read(
                                          workoutInputFocusedProvider.notifier,
                                        )
                                        .state =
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
                                      .watch(
                                        sessionExercisesProvider(session.id),
                                      )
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
                              final headerIcon =
                                  WorkoutIconGenerator.resolveSessionIcon(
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
                                          style: theme.textTheme.displayMedium
                                              ?.copyWith(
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
                              icon: const Icon(
                                Icons.group_add_outlined,
                                size: 20,
                              ),
                              tooltip: 'Gym Buddy',
                              onPressed: () => BuddyShareSheet.show(context),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(
                                Icons.settings_outlined,
                                size: 20,
                              ),
                              tooltip: 'Workout settings',
                              onPressed: () =>
                                  WorkoutSettingsSheet.show(context),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.fullscreen, size: 20),
                              tooltip: 'Dynamic mode',
                              onPressed: () =>
                                  ref
                                          .read(
                                            dynamicWorkoutModeProvider.notifier,
                                          )
                                          .state =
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
                        tonnageText: weightFormat.formatTonnage(
                          liveStats.totalTonnageKg,
                        ),
                        calories: ref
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
                              await repo.closeReopenedSession(
                                session.id,
                                newEndedAt,
                              );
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
              ),
              if (!widget.isEditMode) ...[
                const BuddyPresenceBar(),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 4),
                  child: RestTimerBanner(),
                ),
              ],
              Expanded(
                child: sessionExercises.when(
                  data: (rows) {
                    if (rows.isEmpty) {
                      return Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.fitness_center,
                              size: 56,
                              color: AppColors.primary.withValues(alpha: 0.4),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'No exercises yet',
                              style: theme.textTheme.titleMedium?.copyWith(
                                color: AppColors.secondary,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Tap + Add Exercise to start logging',
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      );
                    }
                    final groups = _groupRows(rows);
                    ExerciseCatalogData exerciseFor(WorkoutExerciseData we) =>
                        catalog.asData?.value.firstWhere(
                          (e) => e.id == we.exerciseId,
                          orElse: () => _placeholderExercise(we.exerciseId),
                        ) ??
                        _placeholderExercise(we.exerciseId);
                    Future<void> openReorder() async {
                      FocusScope.of(context).unfocus();
                      final orderedIds = await ReorderExercisesSheet.show(
                        context,
                        groups: groups,
                        exerciseFor: exerciseFor,
                      );
                      if (orderedIds == null) return;
                      await repo.reorderWorkoutExerciseGroups(
                        sessionId: session.id,
                        orderedWorkoutExerciseIds: orderedIds,
                      );
                      buddySender?.reorder(
                        workoutExerciseIdsInOrder: orderedIds,
                        scope: BuddyScope.both,
                      );
                    }

                    return ListView.builder(
                      // Enough clearance for the floating bar + nav bar.
                      padding: const EdgeInsets.only(bottom: 200),
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      itemCount: groups.length,
                      itemBuilder: (_, i) {
                        final group = groups[i];
                        return _ExerciseGroupTile(
                          key: ValueKey('exercise_group_${group.first.id}'),
                          members: group,
                          onReorder: openReorder,
                          catalogExercises: catalog.asData?.value ?? const [],
                          placeholderExercise: _placeholderExercise,
                          cardBuilder: (we, exercise, dragHandle) =>
                              ActiveExerciseCard(
                                workoutExercise: we,
                                exercise: exercise,
                                sessionExercises: rows,
                                catalogExercises:
                                    catalog.asData?.value ?? const [],
                                firstSetFocusNode: _focusNodeFor(we.id),
                                onCompletedSet:
                                    (completedWorkoutExerciseId, setIndex) =>
                                        _advanceWithinLinkedGroup(
                                          rows,
                                          completedWorkoutExerciseId,
                                          setIndex,
                                        ),
                                onRemove: () {
                                  if (buddySender != null) {
                                    buddySender.removeExercise(
                                      workoutExerciseId: we.id,
                                      scope: BuddyScope.mine,
                                    );
                                  } else {
                                    repo.removeWorkoutExercise(we.id);
                                  }
                                },
                                dragHandle: dragHandle,
                              ),
                        );
                      },
                    );
                  },
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (e, _) => Center(child: HxLoadError(e)),
                ),
              ),
            ],
          ),
        ),
        // ── Floating action bar ─────────────────────────────────────────
        // Hidden while the keyboard is up (logging kg/reps/RPE) so it never
        // covers the field being edited; slides back in once it closes.
        KeyboardObstructionScope(
          hidden: keyboardOpen,
          hiddenOffset: 140,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                8,
                16,
                widget.isEditMode ? 16 : HxNavBar.clearanceOf(context) - 18,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _FloatyButton(
                      text: 'Exercise',
                      icon: Icons.add,
                      isPrimary: false,
                      onTap: () async {
                        final results = await ExercisePickerSheet.show(context);
                        if (results == null ||
                            results.isEmpty ||
                            !context.mounted) {
                          return;
                        }
                        final circuitIds = <int>{};
                        for (final result in results) {
                          if (!context.mounted) return;
                          if (result.circuitId != null) {
                            if (!circuitIds.contains(result.circuitId!)) {
                              circuitIds.add(result.circuitId!);
                              await ref
                                  .read(circuitsRepositoryProvider)
                                  .addCircuitToSession(
                                    sessionId: session.id,
                                    circuitId: result.circuitId!,
                                  );
                            }
                            continue;
                          }
                          final picked = result.exercise;
                          final String? variant =
                              result.equipmentVariant ??
                              ((results.length > 1 ||
                                      result.equipmentAlreadyChosen)
                                  ? picked.modality
                                  : await EquipmentVariantSheet.show(
                                      context,
                                      picked,
                                    ));
                          if (variant == null) continue;
                          if (buddySender != null) {
                            await buddySender.addExercise(
                              exerciseId: picked.id,
                              equipmentVariant: variant,
                              scope: BuddyScope.both,
                              targetSets: result.targetSets,
                              targetReps: result.targetReps,
                              targetWeightKg: result.targetWeightKg,
                              targetDurationSeconds:
                                  result.targetDurationSeconds,
                            );
                          } else {
                            await repo.addExerciseToSession(
                              sessionId: session.id,
                              exerciseId: picked.id,
                              equipmentVariant: variant,
                              targetSets: result.targetSets,
                              targetReps: result.targetReps,
                              targetWeightKg: result.targetWeightKg,
                              targetDurationSeconds:
                                  result.targetDurationSeconds,
                            );
                          }
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: _FloatyButton(
                      text: widget.isEditMode ? 'Done' : 'Finish',
                      icon: Icons.check,
                      isPrimary: true,
                      onTap: () async {
                        if (widget.isEditMode) {
                          Navigator.of(context).pop();
                          return;
                        }
                        await _showFinishSummary(session);
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  bool _keyboardOpen(BuildContext context) =>
      View.of(context).viewInsets.bottom > 0;

  // Lazily read on first use, which is always a build while mounted: the
  // Finish dialog keeps calling [_elapsed] after this view is disposed, when
  // a `ref.read` would throw.
  late final Clock _clock = ref.read(clockProvider);

  DateTime _resolvedEndedAt(DateTime startedAt, DateTime? fixedEndedAt) {
    if (fixedEndedAt != null) return fixedEndedAt;
    final now = _clock.now();
    if (now.difference(startedAt).inHours >= 12) {
      return startedAt.add(const Duration(minutes: 45));
    }
    return now;
  }

  String _elapsed(DateTime startedAt, {DateTime? fixedEndedAt}) {
    final ended = _resolvedEndedAt(startedAt, fixedEndedAt);
    final d = ended.difference(startedAt);
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  FocusNode _focusNodeFor(int workoutExerciseId) {
    return _firstSetFocusNodes.putIfAbsent(workoutExerciseId, FocusNode.new);
  }

  bool _advanceWithinLinkedGroup(
    List<WorkoutExerciseData> rows,
    int workoutExerciseId,
    int setIndex,
  ) {
    final currentIndex = rows.indexWhere((r) => r.id == workoutExerciseId);
    if (currentIndex < 0) return false;
    final currentEx = rows[currentIndex];
    final group = currentEx.supersetGroup;
    if (group == null) return false;

    final groupRows = rows.where((r) => r.supersetGroup == group).toList()
      ..sort((a, b) => a.orderIndex.compareTo(b.orderIndex));
    if (groupRows.length <= 1) return false;
    final groupIndex = groupRows.indexWhere((r) => r.id == workoutExerciseId);
    if (groupIndex < 0) return false;

    // Either the round ended (the group rests — restTimerAutoStartProvider
    // starts that from the database change) or the user moves straight on to
    // the next linked exercise. Both want the keyboard out of the way.
    FocusManager.instance.primaryFocus?.unfocus();
    return true;
  }

  ExerciseCatalogData _placeholderExercise(int id) => ExerciseCatalogData(
    id: id,
    name: 'Loading…',
    primaryMuscle: '',
    equipment: '',
    mechanics: '',
    force: '',
    plane: '',
    defaultRestSeconds: 120,
    maxEffortEligibility: 'unsuitable',
    isCustom: false,
    category: 'strength',
    modality: 'barbell',
    cnsScore: 3,
    recoveryImpact: 3,
    loggingMetric: 'weight_reps',
    supportsWeightedBodyweight: false,
    isReviewed: false,
  );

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
      builder: (ctx) => AlertDialog(
        title: const Text('Close active workout?'),
        content: const Text('Choose what to do with this workout:'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton.tonal(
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
            child: const Text('Keep Workout'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await repo.deleteSession(sessionId);
              edits.clear(sessionId);
              wearSync.notifySessionEnded(sessionUuid);
            },
            child: const Text(
              'Discard Workout',
              style: TextStyle(color: Colors.redAccent),
            ),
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
            return AlertDialog(
              title: const Text('Finish Workout'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Workout icon:'),
                  const SizedBox(height: 8),
                  WorkoutIconQuickStrip(
                    selectedIcon: selectedIcon,
                    onSelected: (icon) =>
                        setStateDialog(() => selectedIcon = icon),
                  ),
                  const SizedBox(height: 16),
                  if (isPreparedProgram) ...[
                    Text(
                      'Program workout:',
                      style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                        color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      defaultWorkoutName,
                      style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Prepared program names stay unchanged.',
                      style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                        color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ] else ...[
                    const Text('Name this workout:'),
                    const SizedBox(height: 8),
                    TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Text(
                        'Duration: ${_elapsed(session.startedAt, fixedEndedAt: currentEndedAt)}',
                      ),
                      const SizedBox(width: 8),
                      InkWell(
                        onTap: () async {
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
                          if (newMins != null && newMins > 0 && ctx.mounted) {
                            setStateDialog(() {
                              currentEndedAt = session.startedAt.add(
                                Duration(minutes: newMins),
                              );
                            });
                          }
                        },
                        child: Text(
                          'Change',
                          style: TextStyle(
                            color: AppColors.primary,
                            fontWeight: FontWeight.bold,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: isFinishing ? null : () => Navigator.pop(ctx),
                  child: const Text('Resume'),
                ),
                TextButton(
                  onPressed: isFinishing
                      ? null
                      : () => completeFinish(
                          ctx,
                          setStateDialog,
                          saveTemplate: true,
                        ),
                  child: const Text('Save as template'),
                ),
                FilledButton(
                  onPressed: isFinishing
                      ? null
                      : () => completeFinish(
                          ctx,
                          setStateDialog,
                          saveTemplate: false,
                        ),
                  child: isFinishing
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Finish'),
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

// ─────────────────────────────────────────────────────────────────────────────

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
                  style: const TextStyle(
                    color: Colors.white,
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

class _FloatyButton extends StatefulWidget {
  final String text;
  final IconData icon;
  final VoidCallback onTap;
  final bool isPrimary;

  const _FloatyButton({
    required this.text,
    required this.icon,
    required this.onTap,
    required this.isPrimary,
  });

  @override
  State<_FloatyButton> createState() => _FloatyButtonState();
}

class _FloatyButtonState extends State<_FloatyButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final bgColor = widget.isPrimary
        ? AppColors.primary
        : AppColors.surfaceContainer;
    final textColor = widget.isPrimary
        ? Colors.white
        : theme.colorScheme.onSurface;
    final borderColor = widget.isPrimary
        ? Colors.transparent
        : AppColors.outlineVariant;

    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapCancel: () => setState(() => _pressed = false),
      onTapUp: (_) => setState(() => _pressed = false),
      onTap: () {
        Haptics.light();
        widget.onTap();
      },
      child: AnimatedScale(
        scale: _pressed ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 100),
        curve: Curves.easeOut,
        child: AnimatedOpacity(
          opacity: _pressed ? 0.85 : 1.0,
          duration: const Duration(milliseconds: 100),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(32),
              border: Border.all(color: borderColor),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.15),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(widget.icon, color: textColor, size: 20),
                const SizedBox(width: 8),
                Text(
                  widget.text,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: textColor,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WorkoutTimerText extends StatelessWidget {
  final DateTime startedAt;
  final DateTime? fixedEndedAt;
  final String Function(DateTime startedAt, {DateTime? fixedEndedAt})
  formatElapsed;

  const _WorkoutTimerText({
    required this.startedAt,
    required this.fixedEndedAt,
    required this.formatElapsed,
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: Stream.periodic(const Duration(seconds: 1)),
      builder: (context, _) {
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                formatElapsed(startedAt, fixedEndedAt: fixedEndedAt),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                ),
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
              ),
            ),
            const SizedBox(width: 3),
            Icon(
              Icons.edit_outlined,
              size: 10,
              color: AppColors.primary.withValues(alpha: 0.8),
            ),
          ],
        );
      },
    );
  }
}

class _ActiveWorkoutStatsBar extends StatelessWidget {
  final DateTime startedAt;
  final DateTime? fixedEndedAt;
  final String Function(DateTime startedAt, {DateTime? fixedEndedAt})
  formatElapsed;
  final int totalSets;
  final int completedSets;
  final String tonnageText;
  final int? calories;
  final VoidCallback onEditDuration;

  const _ActiveWorkoutStatsBar({
    required this.startedAt,
    required this.fixedEndedAt,
    required this.formatElapsed,
    required this.totalSets,
    required this.completedSets,
    required this.tonnageText,
    required this.calories,
    required this.onEditDuration,
  });

  @override
  Widget build(BuildContext context) {
    final setsText = totalSets == 0
        ? '0'
        : (completedSets == totalSets
              ? '$totalSets'
              : '$completedSets / $totalSets');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.surfaceVariant.withValues(alpha: 0.4),
          width: 1,
        ),
      ),
      child: Row(
        children: [
          // 1. Time / Duration
          Expanded(
            child: InkWell(
              onTap: onEditDuration,
              borderRadius: BorderRadius.circular(10),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.timer_outlined,
                          size: 12,
                          color: AppColors.primary.withValues(alpha: 0.85),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'TIME',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: AppColors.secondary,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    _WorkoutTimerText(
                      startedAt: startedAt,
                      fixedEndedAt: fixedEndedAt,
                      formatElapsed: formatElapsed,
                    ),
                  ],
                ),
              ),
            ),
          ),
          Container(
            height: 28,
            width: 1,
            color: AppColors.surfaceVariant.withValues(alpha: 0.6),
          ),
          // 2. Sets
          Expanded(
            child: _StatColumn(
              icon: Icons.format_list_numbered_rounded,
              iconColor: const Color(0xFFFF9800),
              label: 'SETS',
              value: setsText,
            ),
          ),
          Container(
            height: 28,
            width: 1,
            color: AppColors.surfaceVariant.withValues(alpha: 0.6),
          ),
          // 3. Volume / Tonnage
          Expanded(
            child: _StatColumn(
              icon: Icons.fitness_center_rounded,
              iconColor: const Color(0xFF26C6DA),
              label: 'VOLUME',
              value: tonnageText,
            ),
          ),
          Container(
            height: 28,
            width: 1,
            color: AppColors.surfaceVariant.withValues(alpha: 0.6),
          ),
          Expanded(
            child: Tooltip(
              message:
                  'Estimated active calories above rest. Includes logged '
                  'sets and brief recovery; rounded down to 5 kcal.',
              child: _StatColumn(
                icon: Icons.local_fire_department_outlined,
                iconColor: AppColors.primary,
                label: 'KCAL',
                value: calories == null ? '…' : '≈$calories',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatColumn extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;

  const _StatColumn({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 12, color: iconColor.withValues(alpha: 0.85)),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: AppColors.secondary,
                  letterSpacing: 0.8,
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  value,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                  ),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
