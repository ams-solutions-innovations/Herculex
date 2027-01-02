import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/core/utils/units.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/components/hx_nav_bar.dart';
import 'package:herculex/design_system/components/keyboard_obstruction_scope.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/theme/haptics.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/buddy/application/buddy_providers.dart';
import 'package:herculex/features/buddy/domain/buddy_scope.dart';
import 'package:herculex/features/buddy/presentation/buddy_presence_bar.dart';
import 'package:herculex/features/buddy/presentation/buddy_share_sheet.dart';
import 'package:herculex/features/programs/application/programs_providers.dart';
import 'package:herculex/features/programs/presentation/sheets/weekly_adaptation_sheet.dart';
import 'package:herculex/features/shell/main_scaffold.dart';
import 'package:herculex/features/workout_import/domain/imported_workout.dart';
import 'package:herculex/features/workout_report/presentation/report_context_sheet.dart';
import 'package:herculex/features/workouts/application/circuits_providers.dart';
import 'package:herculex/features/workouts/application/finish_workout_action.dart';
import 'package:herculex/features/workouts/application/rest_timer_auto_start.dart';
import 'package:herculex/features/workouts/application/workout_edit_controller.dart';
import 'package:herculex/features/workouts/application/workout_options_providers.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/features/workouts/domain/circuit_stats.dart';
import 'package:herculex/features/workouts/domain/next_exercise.dart';
import 'package:herculex/features/workouts/domain/superset_units.dart';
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
import 'package:herculex/features/workouts/presentation/widgets/routine_keep_card.dart';
import 'package:herculex/features/workouts/presentation/widgets/workout_icon_badge.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

part 'active_workout_view/_controls.part.dart';
part 'active_workout_view/_dialogs.part.dart';
part 'active_workout_view/_exercise_group.part.dart';
part 'active_workout_view/_header.part.dart';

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

  /// Where each exercise card is, so a superset can scroll to its partner.
  final Map<int, GlobalKey> _cardKeys = {};

  /// Keyboard inset seen by the previous [didChangeMetrics] call.
  double _lastBottomInset = 0;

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
    final sessionExercises = ref.watch(sessionExercisesProvider(session.id));
    if (!widget.isEditMode) {
      ref.listen(justCompletedSetProvider, (_, set) {
        final rows = sessionExercises.valueOrNull;
        if (set == null || rows == null) return;
        _advanceWithinLinkedGroup(rows, set.workoutExerciseId);
      });
    }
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
              _header(session),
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
                    final groups = supersetUnits(
                      rows,
                      (we) => we.supersetGroup,
                    );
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
                        groups: [
                          for (final group in groups)
                            [
                              for (final we in group)
                                (
                                  id: we.id,
                                  exercise: exerciseFor(we),
                                  equipmentVariant: we.equipmentVariant,
                                  workingSets:
                                      setsForWorkoutExerciseProvider(
                                        we.id,
                                      ).select(
                                        (sets) =>
                                            sets.valueOrNull
                                                ?.where((s) => !s.isWarmup)
                                                .length ??
                                            0,
                                      ),
                                ),
                            ],
                        ],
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
                                key: _cardKeys.putIfAbsent(
                                  we.id,
                                  GlobalKey.new,
                                ),
                                workoutExercise: we,
                                exercise: exercise,
                                sessionExercises: rows,
                                catalogExercises:
                                    catalog.asData?.value ?? const [],
                                firstSetFocusNode: _focusNodeFor(we.id),
                                onCompletedSet: (_) => FocusManager
                                    .instance
                                    .primaryFocus
                                    ?.unfocus(),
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
                              targetRepsMax: result.targetRepsMax,
                              targetWeightKg: result.targetWeightKg,
                              targetDurationSeconds:
                                  result.targetDurationSeconds,
                              plannedIntent: result.plannedIntent,
                            );
                          } else {
                            await repo.addExerciseToSession(
                              sessionId: session.id,
                              exerciseId: picked.id,
                              equipmentVariant: variant,
                              targetSets: result.targetSets,
                              targetReps: result.targetReps,
                              targetRepsMax: result.targetRepsMax,
                              targetWeightKg: result.targetWeightKg,
                              targetDurationSeconds:
                                  result.targetDurationSeconds,
                              plannedIntent: result.plannedIntent,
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

  /// After a set of a superset, logged here or on the watch: brings the
  /// partner that is up next into view.
  void _advanceWithinLinkedGroup(
    List<WorkoutExerciseData> rows,
    int workoutExerciseId,
  ) {
    if (!ref.read(supersetAutoScrollProvider)) return;
    // Not away from a number being typed.
    if (ref.read(workoutInputFocusedProvider)) return;

    final slots = [
      for (final r in rows)
        ExerciseSlot(id: r.id, supersetGroup: r.supersetGroup),
    ];
    final current = slots.where((s) => s.id == workoutExerciseId).firstOrNull;
    if (current == null) return;
    final next = nextInSuperset(slots, current, {
      for (final r in rows)
        r.id:
            ref
                .read(setsForWorkoutExerciseProvider(r.id))
                .valueOrNull
                ?.any((s) => !s.isCompleted) ??
            false,
    });
    if (next == null || slots[next].id == workoutExerciseId) return;
    final card = _cardKeys[slots[next].id]?.currentContext;
    if (card == null) return;
    unawaited(
      Scrollable.ensureVisible(
        card,
        alignment: 0.1,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOutCubic,
      ),
    );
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
}
