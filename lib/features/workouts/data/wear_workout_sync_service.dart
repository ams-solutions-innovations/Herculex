import 'dart:async';
import 'dart:convert';
import 'package:drift/drift.dart'
    show BooleanExpressionOperators, QueryRow, TableUpdate, Value, Variable;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/utils/units.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/nutrition/data/watch_command_inbox.dart';
import 'package:herculex/features/nutrition/data/wear_sync_contract.dart';
import 'package:herculex/features/nutrition/data/wear_sync_service.dart';
import 'package:herculex/features/programs/domain/schedule_status.dart';
import 'package:herculex/features/shell/main_scaffold.dart';
import 'package:herculex/features/workout_report/data/workout_report_journal.dart';
import 'package:herculex/features/workouts/application/rest_timer_controller.dart';
import 'package:herculex/features/workouts/application/workout_target_providers.dart';
import 'package:herculex/features/workouts/application/calendar_providers.dart';
import 'package:herculex/features/workouts/application/workout_options_providers.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/features/workouts/data/planned_session_resolver.dart';
import 'package:herculex/features/workouts/data/accessories_repository.dart';
import 'package:herculex/features/workouts/data/scheduled_workout_service.dart';
import 'package:herculex/features/workouts/data/watch_discard_questions.dart';
import 'package:herculex/features/workouts/data/watch_lift_history.dart';
import 'package:herculex/features/workouts/data/workout_heart_repository.dart';
import 'package:herculex/features/workouts/data/workouts_repository.dart';
import 'package:herculex/features/workouts/domain/active_workout_notification_target.dart';
import 'package:herculex/features/workouts/domain/calisthenics_set_plan.dart';
import 'package:herculex/features/workouts/domain/equipment_variants.dart';
import 'package:herculex/features/workouts/domain/routine_keep.dart';
import 'package:herculex/features/workouts/domain/set_prescription_metadata.dart';
import 'package:herculex/features/workouts/domain/watch_exercise_resolver.dart';
import 'package:herculex/features/workouts/domain/workout_target_resolver.dart';
import 'package:shared_preferences/shared_preferences.dart';

part 'apple_watch_workout_sync.part.dart';
part 'wear_workout_sync_service/watch_extras.part.dart';

class WearWorkoutSyncService {
  final WorkoutsRepository _workoutsRepository;
  final WearSyncService _wearSyncService;
  final AppDatabase _db;
  final Ref _ref;
  String? _lastAdaptiveWatchInput;
  int _lastCurrentExerciseIndex = 0;
  int _lastCurrentSetIndex = 0;
  int? _lastSyncedSessionId;
  String? _lastSyncedEntityId;

  /// Every session pushed to the watch by this instance. One of these missing
  /// from the database was discarded, not merely unknown.
  final Set<String> _pushedEntityIds = {};
  bool _isApplyingRemoteSession = false;
  bool _disposed = false;
  DateTime? _suppressOutboundUntil;
  Future<void> _remoteApplyQueue = Future.value();

  /// A local edit that landed inside the post-apply echo window, held until
  /// the window closes instead of being dropped.
  Timer? _pendingOutboundTimer;
  WorkoutSessionData? _pendingOutboundSession;

  /// Outbound pushes run one at a time (see [pushActiveSessionToWatch]).
  Future<void>? _pushDrain;
  WorkoutSessionData? _queuedPush;
  late final SharedPreferences _prefs;
  late final WearRevisionAllocator _revisionAllocator;
  final WearDedupeState _remoteDedupe = WearDedupeState();
  final Map<String, _PhoneSetSyncState> _setSyncStates = {};

  static const _setSyncStatesPreferenceKey = 'wear_workout_set_sync_states_v1';

  /// Rows a watch made under its own ids, keyed by session, kind and that id.
  /// Without it every message from the watch would add them all again.
  final Map<String, int> _watchRowIds = {};

  static const _watchRowIdsPreferenceKey = 'wear_workout_watch_row_ids_v1';

  WearWorkoutSyncService(
    this._workoutsRepository,
    this._wearSyncService,
    this._db,
    this._ref,
  ) {
    _prefs = _ref.read(sharedPreferencesProvider);
    _revisionAllocator = WearRevisionAllocator(_prefs, 'workout');
    _restoreSetSyncStates();
    _restoreWatchRowIds();
    WearSyncService.onAppleWatchWorkoutEvent = _handleAppleWatchWorkoutEvent;
    WearSyncService.onWatchWorkoutStarted = _handleWatchWorkoutStarted;
    WearSyncService.onWatchWorkoutUpdated = _handleWatchWorkoutUpdated;
    WearSyncService.onWatchWorkoutEnded = _handleWatchWorkoutEnded;
    WearSyncService.onWatchWorkoutSavedAsTemplate =
        _handleWatchWorkoutSavedAsTemplate;
  }

  void dispose() {
    if (WearSyncService.onAppleWatchWorkoutEvent ==
        _handleAppleWatchWorkoutEvent) {
      WearSyncService.onAppleWatchWorkoutEvent = null;
    }
    _disposed = true;
    _pendingOutboundTimer?.cancel();
    _pendingOutboundSession = null;
    _queuedPush = null;
    if (WearSyncService.onWatchWorkoutStarted == _handleWatchWorkoutStarted) {
      WearSyncService.onWatchWorkoutStarted = null;
    }
    if (WearSyncService.onWatchWorkoutUpdated == _handleWatchWorkoutUpdated) {
      WearSyncService.onWatchWorkoutUpdated = null;
    }
    if (WearSyncService.onWatchWorkoutEnded == _handleWatchWorkoutEnded) {
      WearSyncService.onWatchWorkoutEnded = null;
    }
    if (WearSyncService.onWatchWorkoutSavedAsTemplate ==
        _handleWatchWorkoutSavedAsTemplate) {
      WearSyncService.onWatchWorkoutSavedAsTemplate = null;
    }
  }

  bool get shouldSkipOutboundSync {
    if (_isApplyingRemoteSession) {
      return true;
    }
    final until = _suppressOutboundUntil;
    return until != null && DateTime.now().isBefore(until);
  }

  void scheduleOutboundSync(WorkoutSessionData session) {
    if (_disposed) {
      return;
    }
    // Drift emits an active-session update while a watch snapshot is being
    // applied.  Queuing that update and sending it back after the guard used
    // to manufacture a new phone envelope for the exact data we just
    // received, creating a watch -> phone -> watch loop.  The inbound handler
    // has already retained the incoming field versions, so this notification
    // is an echo and must be discarded.  A real local edit happens after the
    // transaction and arrives as a fresh provider update below.
    if (_isApplyingRemoteSession) {
      return;
    }
    final until = _suppressOutboundUntil;
    final now = DateTime.now();
    if (until != null && now.isBefore(until)) {
      // Inbound watch snapshot was just applied, so this Drift notification
      // is most likely its echo — but it may also be a real phone edit made
      // in the same half second (typing a weight right after the watch
      // logged a set). Discarding it lost that edit for good: the watch
      // never heard about it. Hold it until the window closes and push
      // then. An echo costs one redundant message the watch merges as a
      // no-op (same field versions); it never answers a push with a push.
      _pendingOutboundSession = session;
      _schedulePendingPush();
      return;
    }
    _pendingOutboundTimer?.cancel();
    _pendingOutboundTimer = null;
    _pendingOutboundSession = null;
    pushActiveSessionToWatch(session);
  }

  void _schedulePendingPush() {
    if (_disposed) {
      return;
    }
    if (_pendingOutboundSession == null) {
      return;
    }
    final until = _suppressOutboundUntil;
    final wait = until == null
        ? Duration.zero
        : until.difference(DateTime.now()) + const Duration(milliseconds: 50);
    _pendingOutboundTimer?.cancel();
    _pendingOutboundTimer = Timer(wait.isNegative ? Duration.zero : wait, () {
      _pendingOutboundTimer = null;
      final pending = _pendingOutboundSession;
      _pendingOutboundSession = null;
      if (pending != null) {
        scheduleOutboundSync(pending);
      }
    });
  }

  bool get hasActiveSyncedSession =>
      _lastSyncedSessionId != null ||
      (_lastSyncedEntityId != null && _lastSyncedEntityId!.isNotEmpty);

  /// Sets ticked off on the watch, so the rest that follows one can honour the
  /// watch's "Rest starts by itself" switch.
  final Set<int> _completedOnWatch = {};

  /// Whether [setId] was ticked off on the watch. Answers once: ticking the
  /// same set again on the phone is the phone's own tick.
  bool takeCompletedOnWatch(int setId) => _completedOnWatch.remove(setId);

  /// [scheduledToday] are resolved from their program day (rotation,
  /// periodisation and prescription applied, exactly what the phone would
  /// start) and sent as extra entries flagged `scheduledToday`. A scheduled
  /// workout that is a saved template replaces that template's plain entry, so
  /// the watch lists it once.
  Future<void> syncTemplatesToWatch(
    List<WorkoutTemplateData> templates,
    Map<int, List<TemplateExerciseData>> templateExercises,
    Map<int, List<TemplateSetData>> templateSets,
    List<ExerciseCatalogData> catalog, {
    List<TodaysScheduledWorkout> scheduledToday = const [],
  }) async {
    final List<Map<String, dynamic>> jsonList = [];
    final prefs = _ref.read(sharedPreferencesProvider);
    final hintModeRaw = prefs.getString('performance_hint_mode');
    final isNextMode = hintModeRaw != 'last';
    final weightFmt = _ref.read(weightFormatProvider);
    final catalogById = {for (final c in catalog) c.id: c};
    final folderNames = {
      for (final folder in await _db.select(_db.workoutFolders).get())
        folder.id: folder.name,
    };

    final scheduledJson = <Map<String, dynamic>>[];
    // Stamped on every entry so the watch can stop calling a workout "today"
    // after midnight, before the phone has had a chance to push again.
    final now = _ref.read(clockProvider).now();
    final scheduledDate =
        '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
    final coveredTemplateIds = <int>{};
    for (final today in scheduledToday) {
      if (today.isDone ||
          !ScheduleStatus.isOpen(today.schedule.status) ||
          today.schedule.deletedAt != null) {
        continue;
      }
      try {
        final resolver = PlannedSessionResolver(_db);
        final plan = await resolver.prepare(
          await resolver.resolveScheduledWorkout(today.schedule),
          at: now,
        );
        final exJsonList = <Map<String, dynamic>>[];
        for (final ex in plan.exercises) {
          final catalogItem = catalogById[ex.exerciseId];
          if (catalogItem == null) {
            continue;
          }
          final working = ex.sets.where((s) => !s.isWarmup).toList();
          exJsonList.add(
            await _exerciseJson(
              catalogItem: catalogItem,
              targetSets: working.isEmpty ? ex.sets.length : working.length,
              supersetGroup: ex.supersetGroup,
              targetRepsMin: working.firstOrNull?.repsMin,
              sets: [
                for (final s in ex.sets)
                  _WearSetTarget(
                    order: s.index,
                    wireId:
                        'scheduled_set_${today.schedule.id}_${ex.orderIndex}_${s.index}',
                    setType: s.setType,
                    setTypeMetaJson: s.setTypeMetaJson,
                    targetRepsMin: s.repsMin,
                    targetRepsMax: s.repsMax,
                    targetWeightKg: s.weightKg,
                    rpeX10: s.rpeX10,
                    percentOf1Rm: s.percentOf1Rm,
                    isWarmup: s.isWarmup,
                  ),
              ],
              equipmentVariant: ex.equipmentVariant,
              trainingMethod: ex.trainingMethod,
              restSeconds: ex.restSeconds,
              isNextMode: isNextMode,
              weightFmt: weightFmt,
            ),
          );
        }
        if (exJsonList.isEmpty) {
          continue;
        }
        scheduledJson.add({
          'id': 'scheduled_${today.schedule.id}',
          'name': plan.name,
          'scheduledToday': true,
          'scheduledDate': scheduledDate,
          'scheduleTitle': today.title,
          if (today.template != null && _sendsWatchFields)
            'routineId': today.template!.id,
          ..._watchSettingsFields(),
          'exercises': exJsonList,
        });
        final templateId = today.template?.id;
        if (templateId != null) {
          coveredTemplateIds.add(templateId);
        }
      } catch (e) {
        // A broken schedule must not stop the rest of the library syncing.
        debugPrint('Scheduled workout skipped for watch sync: $e');
      }
    }

    for (final template in templates) {
      if (coveredTemplateIds.contains(template.id)) {
        continue;
      }
      final exercises = templateExercises[template.id] ?? [];
      final List<Map<String, dynamic>> exJsonList = [];

      for (final ex in exercises) {
        final catalogItem = catalogById[ex.exerciseId];
        if (catalogItem == null) {
          continue;
        }
        exJsonList.add(
          await _exerciseJson(
            catalogItem: catalogItem,
            targetSets: ex.targetSets,
            supersetGroup: ex.supersetGroup,
            targetRepsMin: ex.targetRepsMin,
            restSeconds: ex.targetRestSeconds,
            sets: [
              for (final ts in templateSets[ex.id] ?? const <TemplateSetData>[])
                _WearSetTarget(
                  order: ts.setOrder,
                  wireId: 'template_set_${ts.id}',
                  setType: ts.setType,
                  setTypeMetaJson: ts.setTypeMetaJson,
                  targetReps: ts.targetReps,
                  targetRepsMin: ts.targetRepsMin,
                  targetRepsMax: ts.targetRepsMax,
                  targetWeightKg: ts.targetWeightKg,
                  rpeX10:
                      SetPrescriptionMetadata.decode(
                            ts.setTypeMetaJson,
                          )['rpeX10']
                          as int?,
                  percentOf1Rm:
                      (SetPrescriptionMetadata.decode(
                                ts.setTypeMetaJson,
                              )['percentOf1Rm']
                              as num?)
                          ?.toDouble(),
                  isWarmup: ts.isWarmup,
                ),
            ],
            isNextMode: isNextMode,
            weightFmt: weightFmt,
          ),
        );
      }

      jsonList.add({
        'id': template.id.toString(),
        'name': template.name,
        if (template.folderId != null) 'folderId': template.folderId,
        if (folderNames[template.folderId] != null)
          'folderName': folderNames[template.folderId],
        if (_sendsWatchFields) 'routineId': template.id,
        ..._watchSettingsFields(),
        'exercises': exJsonList,
      });
    }

    final jsonString = jsonEncode([...scheduledJson, ...jsonList]);
    await _wearSyncService.syncWorkouts(jsonString);
  }

  /// One exercise's watch JSON: last-performance hints, "next" progression
  /// targets and per-set targets. Shared by saved templates and by today's
  /// scheduled workout.
  Future<Map<String, dynamic>> _exerciseJson({
    required ExerciseCatalogData catalogItem,
    required int targetSets,
    required int? supersetGroup,
    required int? targetRepsMin,
    required List<_WearSetTarget> sets,
    required bool isNextMode,
    required WeightFormat weightFmt,
    String? equipmentVariant,
    String? trainingMethod,
    int? restSeconds,
  }) async {
    if (sets.isEmpty) {
      sets = List.generate(
        targetSets,
        (i) => _WearSetTarget(
          order: i + 1,
          wireId: 'planned_${catalogItem.id}_$i',
          setType: 'standard',
          isWarmup: false,
          targetRepsMin: targetRepsMin,
        ),
      );
    }
    final meta = SetPrescriptionMetadata.decode(
      sets.firstOrNull?.setTypeMetaJson,
    );
    equipmentVariant ??=
        CalisthenicsSetPlan.decode(
          sets.firstOrNull?.setTypeMetaJson,
        )?.variant ??
        meta['equipmentVariant'] as String?;
    trainingMethod ??= meta['trainingMethod'] as String?;
    var plan = PlannedExerciseSnapshot(
      exerciseId: catalogItem.id,
      orderIndex: 0,
      restSeconds: 90,
      slotRole: 'main',
      trainingMethod: trainingMethod ?? 'straight_sets',
      why: '',
      equipmentVariant: equipmentVariant,
      allowsAdvancedTechniques: false,
      sets: [
        for (final ts in sets)
          PlannedSetSnapshot(
            index: ts.order,
            repsMin: ts.targetRepsMin ?? ts.targetReps ?? targetRepsMin,
            repsMax:
                ts.targetRepsMax ??
                ts.targetRepsMin ??
                ts.targetReps ??
                targetRepsMin,
            weightKg: ts.targetWeightKg,
            isWarmup: ts.isWarmup,
            setType: ts.setType,
            setTypeMetaJson: ts.setTypeMetaJson,
            intent: 'rir2',
            rpeX10: ts.rpeX10,
            percentOf1Rm: ts.percentOf1Rm,
          ),
      ],
    );
    final prepared = await PlannedSessionResolver(_db).prepare(
      PlannedSessionSnapshot(name: '', exercises: [plan]),
      at: _ref.read(clockProvider).now(),
    );
    plan = prepared.exercises.single;
    if (plan.exerciseId != catalogItem.id) {
      catalogItem = await (_db.select(
        _db.exerciseCatalog,
      )..where((t) => t.id.equals(plan.exerciseId))).getSingle();
    }
    equipmentVariant = plan.equipmentVariant;
    final originalSets = sets;
    sets = [
      for (final (i, row) in plan.sets.indexed)
        _WearSetTarget(
          order: row.index,
          wireId: i < originalSets.length
              ? originalSets[i].wireId
              : 'planned_${catalogItem.id}_$i',
          setType: row.setType,
          isWarmup: row.isWarmup,
          setTypeMetaJson: row.setTypeMetaJson,
          targetRepsMin: row.repsMin,
          targetRepsMax: row.repsMax,
          targetWeightKg: row.weightKg,
          rpeX10: row.rpeX10,
          percentOf1Rm: row.percentOf1Rm,
        ),
    ];
    final resolved = await _ref
        .read(workoutTargetsRepositoryProvider)
        .resolve(
          exercise: catalogItem,
          workoutExercise: plan.targetExercise,
          sets: plan.targetRows,
          goal: _ref.read(workoutProgressionGoalProvider),
          nextMode: _prefs.getString('performance_hint_mode') != 'last',
        );
    final first = resolved.values.firstOrNull;
    final plannedSetsJson = [
      for (final ts in sets)
        {
          'wireId': ts.wireId,
          'setIndex': ts.order,
          'setType': normalizeWearSetType(ts.setType),
          'isWarmup': ts.isWarmup,
          'targetReps': resolved[-ts.order - 1]?.reps,
          'targetRepsMin': ts.targetRepsMin,
          'targetRepsMax': ts.targetRepsMax,
          'targetWeightKg': resolved[-ts.order - 1]?.weightKg,
          if (ts.rpeX10 != null) 'targetRpe': ts.rpeX10! / 10,
          'targetPercentOf1Rm': ts.percentOf1Rm,
          'setTypeMetaJson': ts.setTypeMetaJson,
        },
    ];
    return {
      ..._templateJson(catalogItem, equipmentVariant: equipmentVariant),
      'trainingMethod': plan.trainingMethod,
      'targetSets': targetSets,
      'supersetGroup': supersetGroup,
      'prevWeight': first?.weightKg ?? 0,
      'prevReps': first?.reps ?? 0,
      'plannedSets': plannedSetsJson,
      ...await _watchExerciseFields(
        catalogItem,
        variant: equipmentVariant,
        restSeconds: restSeconds,
      ),
    };
  }

  Future<void> _handleWatchWorkoutStarted(
    String? sessionJson,
    bool jumpToWorkout,
  ) async {
    if (sessionJson == null || sessionJson.isEmpty) {
      return;
    }
    try {
      await _enqueueRemoteApply(() async {
        final envelope = _decodeWorkoutEnvelope(sessionJson);
        final data = envelope.payload;
        if (!_remoteDedupe.wouldAccept(envelope)) {
          _wearLog(envelope, delivery: 'flutter', apply: 'ignored');
          await _wearSyncService.markWatchWorkoutApplied();
          return;
        }
        if (!await _validateWatchSchedule(envelope)) {
          return;
        }
        _wearLog(envelope, delivery: 'flutter', apply: 'accepted');
        _captureCursor(data);

        final activeSession = await _workoutsRepository
            .watchActiveSession()
            .first;
        int sessionId;
        if (activeSession != null &&
            activeSession.sessionUuid == envelope.entityId) {
          // Redundant re-delivery of a "started" event for the session we
          // already adopted from the watch — e.g. the user tapping the
          // "workout started" notification again, or the fast MessageClient
          // path and the durable DataClient fallback both firing. Apply in
          // place instead of destructively ending and recreating the session,
          // which used to wipe/replace an already-progressing workout with
          // whatever snapshot happened to be in this particular event and
          // could leave the UI briefly showing no active session at all.
          sessionId = activeSession.id;
        } else {
          // Ignore delayed starts for completed or unrelated workouts.
          final previous =
              await (_db.select(_db.workoutSessions)
                    ..where((s) => s.sessionUuid.equals(envelope.entityId)))
                  .getSingleOrNull();
          if (activeSession != null || previous != null) {
            _remoteDedupe.commit(envelope);
            await _wearSyncService.markWatchWorkoutApplied();
            if (previous != null) {
              await _wearSyncService.endWorkoutOnWatch(
                envelope.entityId,
                outcome: await _endOutcome(envelope.entityId),
              );
            }
            return;
          }
          sessionId = await _workoutsRepository.startSession(
            sessionUuid: envelope.entityId,
          );
          // This session already exists on the watch (it started it) — mark it
          // as synced so the next push to the watch is treated as an update,
          // not a fresh start (which would otherwise bounce a "start" echo back).
          _lastSyncedSessionId = sessionId;
        }
        await _syncSessionStateToDrift(
          sessionId,
          data,
          sessionEntityId: envelope.entityId,
          fallbackStamp: _fallbackSetStamp(envelope),
        );
        // Only commit the dedupe mark and ack the native host once the
        // workout is durably on the phone. Committing on the earlier
        // wouldAccept() check (as the old combined shouldAccept() did) would
        // mark this revision "seen" even if the write above throws, so a
        // retried delivery of the exact same envelope would then be silently
        // dropped forever instead of reapplied.
        _remoteDedupe.commit(envelope);
        await _wearSyncService.markWatchWorkoutApplied();

        if (jumpToWorkout) {
          _ref.read(mainTabIndexProvider.notifier).state =
              MainTab.train.index; // Jump to workouts tab
        }
      });
    } catch (e, st) {
      debugPrint('Failed to handle watch workout started: $e\n$st');
    }
  }

  Future<void> _handleWatchWorkoutUpdated(String? sessionJson) async {
    if (sessionJson == null || sessionJson.isEmpty) {
      return;
    }
    try {
      await _enqueueRemoteApply(() async {
        final envelope = _decodeWorkoutEnvelope(sessionJson);
        final data = envelope.payload;
        if (!_remoteDedupe.wouldAccept(envelope)) {
          _wearLog(envelope, delivery: 'flutter', apply: 'ignored');
          await _wearSyncService.markWatchWorkoutApplied();
          return;
        }
        if (!await _validateWatchSchedule(envelope)) {
          return;
        }
        _wearLog(envelope, delivery: 'flutter', apply: 'accepted');
        _captureCursor(data);

        final activeSession = await _workoutsRepository
            .watchActiveSession()
            .first;
        int sessionId;
        if (activeSession != null) {
          if (activeSession.sessionUuid != envelope.entityId) {
            // Update for a session other than the one currently active on
            // the phone — don't apply it to the wrong session. Full
            // reconciliation (e.g. "A already ended, adopt B instead") is
            // Phase 4 territory; this is intentionally conservative.
            _wearLog(
              envelope,
              delivery: 'flutter',
              apply: 'ignored-entity-mismatch',
            );
            await _wearSyncService.markWatchWorkoutApplied();
            return;
          }
          sessionId = activeSession.id;
        } else {
          final previous =
              await (_db.select(_db.workoutSessions)
                    ..where((s) => s.sessionUuid.equals(envelope.entityId)))
                  .getSingleOrNull();
          if (previous != null) {
            _remoteDedupe.commit(envelope);
            await _wearSyncService.markWatchWorkoutApplied();
            await _wearSyncService.endWorkoutOnWatch(
              envelope.entityId,
              outcome: await _endOutcome(envelope.entityId),
            );
            return;
          }
          // The phone doesn't have a session yet — this update can arrive
          // before (or instead of) an explicit "start" event, e.g. via the
          // durable DataClient fallback after a missed MessageClient send.
          final exercises = data['exercises'] as List<dynamic>?;
          if (exercises == null || exercises.isEmpty) {
            return;
          }
          sessionId = await _workoutsRepository.startSession(
            sessionUuid: envelope.entityId,
          );
          _lastSyncedSessionId = sessionId;
        }
        await _syncSessionStateToDrift(
          sessionId,
          data,
          sessionEntityId: envelope.entityId,
          fallbackStamp: _fallbackSetStamp(envelope),
        );
        // See the matching comment in _handleWatchWorkoutStarted — commit
        // only after the write above has actually succeeded.
        _remoteDedupe.commit(envelope);
        await _wearSyncService.markWatchWorkoutApplied();
      });
      final envelope = _decodeWorkoutEnvelope(sessionJson);
      await _refreshWatchTargets(envelope.payload);
    } catch (e, st) {
      debugPrint('Failed to handle watch workout updated: $e\n$st');
    }
  }

  int? _watchScheduleId(Map<String, dynamic> data) {
    final template = data['template'];
    final id = template is Map ? template['id'] : null;
    if (id is! String || !id.startsWith('scheduled_')) {
      return null;
    }
    return int.tryParse(id.substring('scheduled_'.length));
  }

  Future<bool> _validateWatchSchedule(WearSyncEnvelope envelope) async {
    final id = _watchScheduleId(envelope.payload);
    if (id == null) {
      return true;
    }
    final source = await (_db.select(
      _db.scheduledWorkouts,
    )..where((s) => s.id.equals(id))).getSingleOrNull();
    WorkoutSessionData? linked;
    if (source?.completedSessionId case final sessionId?) {
      linked = await (_db.select(
        _db.workoutSessions,
      )..where((s) => s.id.equals(sessionId))).getSingleOrNull();
    }
    if (source != null &&
        source.deletedAt == null &&
        const [
          ScheduleStatus.planned,
          ScheduleStatus.moved,
          ScheduleStatus.inProgress,
        ].contains(source.status) &&
        (source.completedSessionId == null ||
            linked?.sessionUuid == envelope.entityId)) {
      return true;
    }
    // Offline/stale watch tiles must not revive a skipped or finished workout.
    _remoteDedupe.commit(envelope);
    _wearLog(envelope, delivery: 'flutter', apply: 'ignored-stale-schedule');
    await _wearSyncService.markWatchWorkoutApplied();
    await _wearSyncService.endWorkoutOnWatch(envelope.entityId);
    return false;
  }

  Future<void> _refreshWatchTargets(Map<String, dynamic> data) async {
    final exercises = (data['exercises'] as List<dynamic>? ?? const [])
        .whereType<Map>();
    final adaptive = exercises
        .where(
          (e) =>
              ((e['template'] as Map?)?['plannedSets'] as List?)?.isNotEmpty ??
              false,
        )
        .toList();
    if (adaptive.isEmpty) {
      return;
    }
    final inputs = [
      for (final e in adaptive)
        [
          for (final s
              in (e['sets'] as List<dynamic>? ?? const []).whereType<Map>())
            [
              s['wireId'],
              s['setIndex'],
              s['weight'],
              s['reps'],
              s['rpe'],
              s['completed'],
            ],
        ],
    ];
    final signature = jsonEncode(inputs);
    if (signature == _lastAdaptiveWatchInput) {
      return;
    }
    final session = await _workoutsRepository.watchActiveSession().first;
    if (session == null) {
      return;
    }
    _lastAdaptiveWatchInput = signature;
    _pendingOutboundSession = session;
    _schedulePendingPush();
  }

  Future<void> _handleWatchWorkoutEnded(
    String? entityId, [
    bool isDiscard = false,
  ]) async {
    try {
      await _enqueueRemoteApply(() async {
        final activeSession = await _workoutsRepository
            .watchActiveSession()
            .first;
        // A null entityId is a defensive fallback (shouldn't happen once both
        // sides are on schemaVersion 2), not a license to end anything — a
        // non-null, non-matching entityId is a hard no-op so an end event for
        // a session the phone already moved on from can't kill the wrong one.
        if (activeSession != null &&
            (entityId == null || activeSession.sessionUuid == entityId)) {
          if (isDiscard) {
            await _workoutsRepository.deleteSession(activeSession.id);
          } else {
            await _workoutsRepository.endSession(activeSession.id);
            // Not awaited: this runs inside the remote-apply queue, and a
            // network calendar sync there stalled every watch event and phone
            // push behind it for seconds.
            unawaited(_mirrorToCalendar());
          }
          // Echo the end back. A phone push already on its way when the watch
          // finished would otherwise leave the workout running over there.
          // Only for a session this call actually ended: the watch answers an
          // end with its own, and echoing that one too would never stop.
          final endedUuid = entityId ?? activeSession.sessionUuid;
          if (endedUuid != null && endedUuid.isNotEmpty) {
            await _wearSyncService.endWorkoutOnWatch(
              endedUuid,
              outcome: isDiscard ? 'discarded' : 'saved',
            );
          }
        }
        _lastSyncedSessionId = null;
        _lastSyncedEntityId = null;
        if (entityId != null && entityId.isNotEmpty) {
          await _wearSyncService.markWatchWorkoutEnded(entityId);
          _setSyncStates.removeWhere((key, _) => key.startsWith('$entityId:'));
          _persistSetSyncStates();
        }
      });
    } catch (e, st) {
      debugPrint('Failed to handle watch workout ended: $e\n$st');
    }
  }

  Future<void> _mirrorToCalendar() async {
    try {
      if (!_ref.read(calendarSyncEnabledProvider)) return;
      await _ref
          .read(calendarServiceProvider)
          .syncTwoWay(calendarId: _ref.read(selectedCalendarIdProvider));
    } catch (e, st) {
      debugPrint('Calendar sync after watch workout failed: $e\n$st');
    }
  }

  Future<void> _handleWatchWorkoutSavedAsTemplate(String? entityId) async {
    try {
      final activeSession = await _workoutsRepository
          .watchActiveSession()
          .first;
      if (activeSession != null &&
          (entityId == null || activeSession.sessionUuid == entityId)) {
        // Find existing templates with the same name to append a number if needed
        final templates = await _db.select(_db.workoutTemplates).get();
        final baseName = "Watch Template";
        String templateName = baseName;
        int counter = 1;
        while (templates.any((t) => t.name == templateName)) {
          counter++;
          templateName = "$baseName $counter";
        }

        final templatesRepo = _ref.read(templatesRepositoryProvider);
        await templatesRepo.saveSessionAsTemplate(
          activeSession.id,
          templateName,
        );
      }
    } catch (e, st) {
      debugPrint('Failed to handle watch workout saved as template: $e\n$st');
    }
  }

  Future<void> _enqueueRemoteApply(Future<void> Function() apply) {
    // _remoteApplyQueue is the shared anchor every call chains onto to keep
    // applies serialized. Future.then() without an onError handler leaves the
    // receiver's error unhandled on the chained future — if `apply()` throws
    // (a malformed watch payload, a Drift write failure, ...), the plain
    // `.then()` this used to be would turn _remoteApplyQueue itself into a
    // permanently-errored future, and every later call chaining onto it would
    // never invoke its own apply() body at all: watch sync would silently
    // stop working until the app restarts. Reset the anchor with
    // catchError() so one failed apply can't poison the ones after it, while
    // `result` (returned to this call's own caller) still carries the real
    // error so the existing per-call try/catch keeps logging it.
    //
    // _isApplyingRemoteSession/_suppressOutboundUntil are owned entirely by
    // this queue, set/reset atomically around apply() itself, rather than by
    // each caller's own outer `finally` (the pre-Phase-5 shape). A caller's
    // `finally` runs as soon as *that caller's* await resolves, which isn't
    // necessarily in lockstep with the next queued closure actually starting
    // — a second call already chained onto the same queue could begin (and
    // set the flag true) a moment before the first call's `finally` cleared
    // it back to false, briefly clobbering the second call's still-in-flight
    // echo guard. Doing both inside the chain makes each queued apply's
    // guard window exactly bracket its own execution, with no gap for
    // another chain link to interleave through.
    final result = _remoteApplyQueue.catchError((_) {}).then((_) async {
      if (_disposed) {
        return;
      }
      _isApplyingRemoteSession = true;
      try {
        await apply();
      } finally {
        _isApplyingRemoteSession = false;
        _suppressOutboundUntil = DateTime.now().add(
          const Duration(milliseconds: 500),
        );
        // A held local edit waits out this new window too.
        _schedulePendingPush();
      }
    });
    _remoteApplyQueue = result.catchError((_) {});
    return result;
  }

  WearSyncEnvelope _decodeWorkoutEnvelope(String sessionJson) {
    return WearSyncEnvelope.decode(
      sessionJson,
      fallbackEntity: wearSyncEntityActiveWorkout,
      fallbackEntityId: 'watch_active_workout',
      fallbackOrigin: wearSyncOriginWatch,
    );
  }

  WearSyncStamp _fallbackSetStamp(WearSyncEnvelope envelope) {
    // Pre-field-version peers still carry an envelope revision.  Treat it as
    // the version of every set field so they remain interoperable, while new
    // peers get the stronger independent versions below.
    return WearSyncStamp(revision: envelope.revision, origin: envelope.origin);
  }

  void _wearLog(
    WearSyncEnvelope envelope, {
    required String delivery,
    required String apply,
  }) {
    debugPrint(
      'WearSync entity=${envelope.entity} revision=${envelope.revision} '
      'origin=${envelope.origin} entityId=${envelope.entityId} '
      'delivery=$delivery apply=$apply',
    );
  }

  /// Call when the active session on the phone ends (finished or discarded)
  /// so the watch tears down its session and stops surfacing it in the
  /// background (ongoing activity, media controls, etc.).
  Future<void> notifySessionEnded([String? sessionUuid]) async {
    final targetEntityId = (sessionUuid != null && sessionUuid.isNotEmpty)
        ? sessionUuid
        : (_lastSyncedEntityId ?? '');
    _lastSyncedSessionId = null;
    _lastSyncedEntityId = null;
    if (targetEntityId.isNotEmpty) {
      _setSyncStates.removeWhere(
        (key, _) => key.startsWith('$targetEntityId:'),
      );
      _persistSetSyncStates();
    }
    // Behind any push already in flight, so the end is what the watch hears
    // last. Pushes still waiting see the session has ended and drop out.
    final send = _remoteApplyQueue
        .catchError((_) {})
        .then(
          (_) async => _wearSyncService.endWorkoutOnWatch(
            targetEntityId,
            outcome: await _endOutcome(targetEntityId),
          ),
        );
    _remoteApplyQueue = send.catchError((_) {});
    await send;
  }

  /// How the session [entityId] ended: `saved`, `discarded`, or null when the
  /// database cannot say (still active, or never known here).
  Future<String?> _endOutcome(String entityId) async {
    final row = await (_db.select(
      _db.workoutSessions,
    )..where((s) => s.sessionUuid.equals(entityId))).getSingleOrNull();
    if (row == null) {
      // The set above is empty after a restart; the database still knows.
      final gone =
          _pushedEntityIds.contains(entityId) ||
          await WatchCommandInbox(_db).isWorkoutOver(entityId);
      return gone ? 'discarded' : null;
    }
    if (row.deletedAt != null) return 'discarded';
    return row.endedAt != null ? 'saved' : null;
  }

  /// False once [sessionId] has been finished or discarded. A push holds a
  /// snapshot of the session row from when it was scheduled, which can be older
  /// than that.
  Future<bool> _isSessionStillActive(int sessionId) async {
    final row = await (_db.select(
      _db.workoutSessions,
    )..where((s) => s.id.equals(sessionId))).getSingleOrNull();
    return row != null && row.endedAt == null && row.deletedAt == null;
  }

  /// Indexes the catalog for inbound watch matching.
  ///
  /// Aliases come from both the normalized [ExerciseAliases] table and the
  /// denormalized `aka` blob, because seeded rows carry them in `aka` while
  /// custom exercises write the table.
  Future<WatchExerciseIndex> _buildResolver(
    List<ExerciseCatalogData> catalog,
  ) async {
    final aliasRows = await _db.select(_db.exerciseAliases).get();
    final aliasesById = <int, List<String>>{};
    for (final row in aliasRows) {
      (aliasesById[row.exerciseId] ??= []).add(row.alias);
    }
    return WatchExerciseIndex.build([
      for (final exercise in catalog)
        ResolvableExercise(
          id: exercise.id,
          slug: exercise.slug,
          name: exercise.name,
          aliases: [
            ...?aliasesById[exercise.id],
            ...WorkoutsRepository.splitAka(exercise.aka),
          ],
        ),
    ]);
  }

  void _restoreSetSyncStates() {
    final encoded = _prefs.getString(_setSyncStatesPreferenceKey);
    if (encoded == null || encoded.isEmpty) {
      return;
    }
    try {
      final decoded = jsonDecode(encoded);
      if (decoded is! Map) {
        return;
      }
      for (final entry in decoded.entries) {
        if (entry.key is! String) {
          continue;
        }
        final state = _PhoneSetSyncState.fromJson(entry.value);
        if (state != null) {
          _setSyncStates[entry.key as String] = state;
        }
      }
    } catch (_) {
      // Metadata is an optimization around the durable workout data.  A
      // malformed legacy preference must never prevent a workout from
      // opening; the current phone values will be stamped on their next push.
      _setSyncStates.clear();
    }
  }

  void _persistSetSyncStates() {
    // Keep only currently useful metadata. A normal workout has tens of sets;
    // this defensive cap prevents abandoned old sessions from making a small
    // preference become unbounded over years of usage.
    if (_setSyncStates.length > 512) {
      final staleKeys = _setSyncStates.keys.take(_setSyncStates.length - 512);
      for (final key in staleKeys.toList()) {
        _setSyncStates.remove(key);
      }
    }
    unawaited(
      _prefs.setString(
        _setSyncStatesPreferenceKey,
        jsonEncode({
          for (final entry in _setSyncStates.entries)
            entry.key: entry.value.toJson(),
        }),
      ),
    );
  }

  void _restoreWatchRowIds() {
    final encoded = _prefs.getString(_watchRowIdsPreferenceKey);
    if (encoded == null) return;
    try {
      final decoded = jsonDecode(encoded);
      if (decoded is! Map) return;
      for (final MapEntry(:key, :value) in decoded.entries) {
        if (key is String && value is int) _watchRowIds[key] = value;
      }
    } on FormatException {
      // Only a shortcut: unknown ids are matched as new rows.
    }
  }

  void _persistWatchRowIds() {
    // Same cap as the set states: old sessions never come back.
    final extra = _watchRowIds.length - 1024;
    if (extra > 0) {
      _watchRowIds.keys.take(extra).toList().forEach(_watchRowIds.remove);
    }
    unawaited(
      _prefs.setString(_watchRowIdsPreferenceKey, jsonEncode(_watchRowIds)),
    );
  }

  String _watchRowKey(String sessionEntityId, String prefix, Object? wireId) =>
      '$sessionEntityId|$prefix|$wireId';

  /// The row an incoming wire id stands for: the phone's own, or one it made
  /// for the watch earlier.
  int? _rowIdFor(String sessionEntityId, Object? wireId, String prefix) =>
      _driftIdFromWireId(wireId, prefix) ??
      _watchRowIds[_watchRowKey(sessionEntityId, prefix, wireId)];

  void _rememberWatchRow(
    String sessionEntityId,
    Object? wireId,
    String prefix,
    int rowId,
  ) {
    if (wireId is! String || _driftIdFromWireId(wireId, prefix) != null) return;
    _watchRowIds[_watchRowKey(sessionEntityId, prefix, wireId)] = rowId;
  }

  /// The ids the watch knows this session's rows by, where they differ from the
  /// phone's: sending its own back keeps one identity on both sides.
  Map<String, String> _wireIdsOf(String sessionEntityId) => {
    for (final MapEntry(:key, value: rowId) in _watchRowIds.entries)
      if (key.split('|') case [
        final session,
        final prefix,
        final wireId,
      ] when session == sessionEntityId)
        '$prefix$rowId': wireId,
  };

  String _setSyncStateKey(String sessionEntityId, int setId) =>
      '$sessionEntityId:set_$setId';

  WearSyncStamp _nextLocalSetStamp() => WearSyncStamp(
    revision: _revisionAllocator.next(),
    origin: wearSyncOriginPhone,
  );

  _PhoneSetSyncState _stateForLocalSet(
    String sessionEntityId,
    SetEntryData set, {
    bool persist = true,
  }) {
    final key = _setSyncStateKey(sessionEntityId, set.id);
    final existing = _setSyncStates[key];
    if (existing == null) {
      final stamp = _nextLocalSetStamp();
      final created = _PhoneSetSyncState(
        weightKg: set.weightKg,
        reps: set.reps,
        isCompleted: set.isCompleted,
        completedAt: set.completedAt,
        setTypeMetaJson: set.setTypeMetaJson,
        versions: WearSetSyncVersions(
          weight: stamp,
          reps: stamp,
          completion: stamp,
        ),
      );
      _setSyncStates[key] = created;
      if (persist) {
        _persistSetSyncStates();
      }
      return created;
    }

    // This code runs only for an outbound phone snapshot.  A value different
    // from our remembered winner is therefore a genuine phone-side edit; an
    // incoming watch write updates the state before Drift, so it is never
    // mistaken for a new local edit here.
    if (existing.weightKg != set.weightKg) {
      existing.weightKg = set.weightKg;
      existing.versions = existing.versions.copyWith(
        weight: _nextLocalSetStamp(),
      );
    }
    if (existing.reps != set.reps) {
      existing.reps = set.reps;
      existing.versions = existing.versions.copyWith(
        reps: _nextLocalSetStamp(),
      );
    }
    if (existing.isCompleted != set.isCompleted ||
        existing.completedAt != set.completedAt ||
        existing.setTypeMetaJson != set.setTypeMetaJson) {
      existing.isCompleted = set.isCompleted;
      existing.completedAt = set.completedAt;
      existing.setTypeMetaJson = set.setTypeMetaJson;
      existing.versions = existing.versions.copyWith(
        completion: _nextLocalSetStamp(),
      );
    }
    if (persist) {
      _persistSetSyncStates();
    }
    return existing;
  }

  _ResolvedPhoneSet _mergeRemoteSet({
    required String sessionEntityId,
    required int setId,
    required SetEntryData existing,
    required double incomingWeight,
    required int incomingReps,
    required bool incomingCompleted,
    required DateTime? incomingCompletedAt,
    required WearSetSyncVersions incomingVersions,
  }) {
    final key = _setSyncStateKey(sessionEntityId, setId);
    final existingState = _setSyncStates[key];

    final _PhoneSetSyncState state;
    if (existingState == null) {
      // No local edit metadata exists for this set. Adopt incoming remote
      // versions as the winner so we don't mint a brand-new local stamp
      // at DateTime.now() that inadvertently trumps the watch's edit.
      state = _PhoneSetSyncState(
        weightKg: incomingWeight,
        reps: incomingReps,
        isCompleted: incomingCompleted,
        completedAt: incomingCompletedAt,
        versions: incomingVersions,
      );
      _setSyncStates[key] = state;
      _persistSetSyncStates();
      return _ResolvedPhoneSet(
        weightKg: incomingWeight,
        reps: incomingReps,
        isCompleted: incomingCompleted,
        completedAt: incomingCompletedAt,
      );
    }
    state = existingState;

    var weight = existing.weightKg;
    var reps = existing.reps;
    var completed = existing.isCompleted;
    var completedAt = existing.completedAt;
    var versions = state.versions;

    if (incomingVersions.weight.isNewerThan(versions.weight)) {
      weight = incomingWeight;
      versions = versions.copyWith(weight: incomingVersions.weight);
    }
    if (incomingVersions.reps.isNewerThan(versions.reps)) {
      reps = incomingReps;
      versions = versions.copyWith(reps: incomingVersions.reps);
    }
    if (incomingVersions.completion.isNewerThan(versions.completion)) {
      completed = incomingCompleted;
      completedAt = incomingCompletedAt;
      versions = versions.copyWith(completion: incomingVersions.completion);
    }
    if (incomingVersions.details case final details?
        when details.isNewerThan(versions.detailsStamp)) {
      versions = versions.copyWith(details: details);
    }

    state
      ..weightKg = weight
      ..reps = reps
      ..isCompleted = completed
      ..completedAt = completedAt
      ..versions = versions;
    _setSyncStates[key] = state;
    _persistSetSyncStates();

    return _ResolvedPhoneSet(
      weightKg: weight,
      reps: reps,
      isCompleted: completed,
      completedAt: completedAt,
    );
  }

  Future<void> _syncSessionStateToDrift(
    int sessionId,
    Map<String, dynamic> data, {
    required String sessionEntityId,
    required WearSyncStamp fallbackStamp,
    bool unstampedIsOld = false,
  }) async {
    // Wrapped in a single transaction so a crash/exception partway through
    // (a malformed watch payload, a Drift write failure, ...) rolls back
    // everything applied so far instead of leaving the session in a
    // partially-applied state — see Phase 2 of
    // docs/wear-sync-race-conditions-remediation-plan-2026-08-11.md (ENG-06
    // audit finding "Remote session apply is not wrapped in a Drift
    // transaction").
    final stateBeforeApply = {
      for (final entry in _setSyncStates.entries) entry.key: entry.value.copy(),
    };
    final rowIdsBeforeApply = Map.of(_watchRowIds);
    try {
      await _db.transaction(() async {
        final sourceId = _watchScheduleId(data);
        if (sourceId != null) {
          final source = await (_db.select(
            _db.scheduledWorkouts,
          )..where((s) => s.id.equals(sourceId))).getSingle();
          if (source.deletedAt != null ||
              !const [
                ScheduleStatus.planned,
                ScheduleStatus.moved,
                ScheduleStatus.inProgress,
              ].contains(source.status) ||
              (source.completedSessionId != null &&
                  source.completedSessionId != sessionId)) {
            throw StateError('Scheduled workout changed before watch apply');
          }
          await (_db.update(
            _db.scheduledWorkouts,
          )..where((s) => s.id.equals(sourceId))).write(
            ScheduledWorkoutsCompanion(
              status: const Value(ScheduleStatus.inProgress),
              completedSessionId: Value(sessionId),
            ),
          );
        }
        var catalog = await _db.select(_db.exerciseCatalog).get();
        var resolver = await _buildResolver(catalog);

        // Watch sends 'exercises' array
        final exercises = data['exercises'] as List<dynamic>? ?? [];

        // Get current session exercises, keyed by Drift row id so incoming
        // entries can be matched by wire identity instead of list position —
        // positional matching used to silently substitute/overwrite the wrong
        // exercise (and its sets) whenever a mid-session delete or insert on
        // the watch shifted everything after it by one slot. See Phase 3 of
        // docs/wear-sync-race-conditions-remediation-plan-2026-08-11.md.
        final existingExercises = await _workoutsRepository
            .watchSessionExercises(sessionId)
            .first;
        final existingExerciseById = {
          for (final e in existingExercises) e.id: e,
        };
        final matchedExerciseIds = <int>{};

        for (int i = 0; i < exercises.length; i++) {
          final exData = exercises[i] as Map<String, dynamic>;
          final template = exData['template'] as Map<String, dynamic>?;
          if (template == null) {
            continue;
          }

          final name = template['name'] as String?;
          if (name == null) {
            continue;
          }

          final match = resolver.resolve(
            catalogExerciseId: template['catalogExerciseId'] as int?,
            slug: template['slug'] as String?,
            name: name,
          );
          final rawVariant = template['equipmentVariant'] as String?;
          final equipmentVariant =
              rawVariant != null && isKnownEquipmentVariant(rawVariant)
              ? rawVariant
              : null;

          ExerciseCatalogData? catalogItem = match == null
              ? null
              : catalog.where((c) => c.id == match.exerciseId).firstOrNull;

          if (catalogItem == null) {
            // Genuinely unknown to the phone — every identity and name rung of
            // [WatchExerciseIndex.resolve] missed. Create a minimal custom entry
            // instead of silently dropping the exercise from sync.
            try {
              catalogItem = await _workoutsRepository.createCustomExercise(
                name: name,
                primaryMuscles: const [],
                equipment: 'other',
              );
              catalog = [...catalog, catalogItem];
              resolver = await _buildResolver(catalog);
            } catch (_) {
              // Lost a race with a concurrent sync call creating the same
              // custom exercise (unique index on name+equipment) — re-fetch
              // and use the one that just got created instead of failing this
              // whole update.
              catalog = await _db.select(_db.exerciseCatalog).get();
              resolver = await _buildResolver(catalog);
              final retry = resolver.resolve(name: name);
              catalogItem = retry == null
                  ? null
                  : catalog.where((c) => c.id == retry.exerciseId).firstOrNull;
              if (catalogItem == null) {
                rethrow;
              }
            }
          }

          final existingExerciseId = _rowIdFor(
            sessionEntityId,
            exData['wireId'],
            'exercise_',
          );
          final existingExercise = existingExerciseId == null
              ? null
              : existingExerciseById[existingExerciseId];

          int workoutExerciseId;
          if (existingExercise != null) {
            matchedExerciseIds.add(existingExercise.id);
            workoutExerciseId = existingExercise.id;
            if (existingExercise.exerciseId != catalogItem.id) {
              await _workoutsRepository.substituteExercise(
                workoutExerciseId: workoutExerciseId,
                newExerciseId: catalogItem.id,
                // The incoming full-row wire revision is an authoritative
                // correction, not the phone's "switch from now on" action.
                // Keep wire identities; the journal records the old movement
                // and the report excludes a like-for-like comparison.
                preserveCompletedSets: false,
              );
            }
            if (equipmentVariant != null &&
                existingExercise.equipmentVariant != equipmentVariant) {
              await _workoutsRepository.setEquipmentVariant(
                workoutExerciseId: workoutExerciseId,
                equipmentVariant: equipmentVariant,
                resetUncompletedTargets: false,
              );
            }
          } else {
            // No wireId (a watch-created exercise not yet round-tripped
            // through a full session push) or a wireId the phone doesn't
            // recognize (this session's first time seeing this row) — either
            // way, genuinely new.
            workoutExerciseId = await _workoutsRepository.addExerciseToSession(
              sessionId: sessionId,
              exerciseId: catalogItem.id,
              // The watch used to encode this by renaming the exercise to
              // "Squat (Barbell)", which no phone row could ever match; it now
              // travels as the same per-log variant the phone sheet writes.
              equipmentVariant: equipmentVariant,
            );
            _rememberWatchRow(
              sessionEntityId,
              exData['wireId'],
              'exercise_',
              workoutExerciseId,
            );
          }

          if (existingExercise == null && template['trainingMethod'] != null) {
            await (_db.update(
              _db.workoutExercises,
            )..where((t) => t.id.equals(workoutExerciseId))).write(
              WorkoutExercisesCompanion(
                plannedTrainingMethod: Value(
                  template['trainingMethod'] as String?,
                ),
                plannedPrescriptionWhy: Value(
                  template['prescriptionReason'] as String?,
                ),
              ),
            );
          }

          // A workout started on the watch brings its routine's supersets.
          final supersetGroup =
              (exData['supersetGroup'] ?? template['supersetGroup']) as num?;
          if (existingExercise == null && supersetGroup != null) {
            await (_db.update(
              _db.workoutExercises,
            )..where((t) => t.id.equals(workoutExerciseId))).write(
              WorkoutExercisesCompanion(
                supersetGroup: Value(supersetGroup.toInt()),
              ),
            );
          }

          final restSeconds = (exData['restSeconds'] as num?)?.toInt();
          if (restSeconds != null) {
            await (_db.update(
              _db.workoutExercises,
            )..where((t) => t.id.equals(workoutExerciseId))).write(
              WorkoutExercisesCompanion(targetRestSeconds: Value(restSeconds)),
            );
          }

          // Sync sets, matched by wire identity for the same reason as
          // exercises above.
          final sets = exData['sets'] as List<dynamic>? ?? [];
          final existingSets = await _workoutsRepository
              .watchSetsForWorkoutExercise(workoutExerciseId)
              .first;
          final existingSetById = {for (final s in existingSets) s.id: s};
          final matchedSetIds = <int>{};

          for (int j = 0; j < sets.length; j++) {
            final setData = sets[j] as Map<String, dynamic>;
            final weight = (setData['weight'] as num?)?.toDouble() ?? 0.0;
            final reps = (setData['reps'] as num?)?.toInt() ?? 0;
            final rpeNum = (setData['rpe'] as num?)?.toDouble();
            final rpeX10 = rpeNum != null ? (rpeNum * 10).round() : null;
            final isCompleted = setData['completed'] as bool? ?? false;
            final watchSetType = setData['setType'] as String? ?? 'standard';
            final isWarmup = normalizeWearWarmup(
              setType: watchSetType,
              isWarmup: setData['isWarmup'] as bool?,
            );
            final setType = normalizeWearSetType(watchSetType);
            final accessory = setData['accessory'] as String?;
            final rawMetaJson = setData['setTypeMetaJson'] as String?;
            String? setTypeMetaJson;
            if (rawMetaJson != null &&
                rawMetaJson.isNotEmpty &&
                rawMetaJson != 'null') {
              if (accessory != null &&
                  accessory.isNotEmpty &&
                  accessory != 'None') {
                try {
                  final map = jsonDecode(rawMetaJson) as Map<String, dynamic>;
                  map['watchAccessory'] = accessory;
                  setTypeMetaJson = jsonEncode(map);
                } catch (_) {
                  setTypeMetaJson = rawMetaJson;
                }
              } else {
                setTypeMetaJson = rawMetaJson;
              }
            } else if (accessory != null &&
                accessory.isNotEmpty &&
                accessory != 'None') {
              setTypeMetaJson = jsonEncode({'watchAccessory': accessory});
            }
            final bodyweightKg = (setData['bodyweightKg'] as num?)?.toDouble();
            final chainsKg = (setData['chainsKg'] as num?)?.toDouble();
            final durationSeconds = (setData['durationSeconds'] as num?)
                ?.toInt();
            final distanceM = (setData['distanceM'] as num?)?.toDouble();
            final completedAtEpochMs = (setData['completedAtEpochMs'] as num?)
                ?.toInt();
            final completedAt = completedAtEpochMs == null
                ? null
                : DateTime.fromMillisecondsSinceEpoch(completedAtEpochMs);

            final existingSetId = _rowIdFor(
              sessionEntityId,
              setData['wireId'],
              'set_',
            );
            final existing = existingSetId == null
                ? null
                : existingSetById[existingSetId];
            // The Apple Watch stamps every value it edits, so for a set the
            // phone already knows, no stamp means untouched over there.
            final incomingVersions = WearSetSyncVersions.fromJson(
              setData['syncVersions'],
              fallback:
                  unstampedIsOld &&
                      existing != null &&
                      _setSyncStates.containsKey(
                        _setSyncStateKey(sessionEntityId, existing.id),
                      )
                  ? const WearSyncStamp(revision: 0, origin: 'watch')
                  : fallbackStamp,
            );
            final tools = setData['tools'] as List<dynamic>?;

            if (existing != null) {
              if (tools != null) await _applyWatchTools(existing.id, tools);
              matchedSetIds.add(existing.id);
              final priorState =
                  _setSyncStates[_setSyncStateKey(
                    sessionEntityId,
                    existing.id,
                  )];
              final acceptMeta =
                  priorState == null ||
                  incomingVersions.detailsStamp.isNewerThan(
                    priorState.versions.detailsStamp,
                  );
              if (!acceptMeta) {
                setTypeMetaJson = existing.setTypeMetaJson;
              }
              final merged = _mergeRemoteSet(
                sessionEntityId: sessionEntityId,
                setId: existing.id,
                existing: existing,
                incomingWeight: weight,
                incomingReps: reps,
                incomingCompleted: isCompleted,
                incomingCompletedAt: completedAt,
                incomingVersions: incomingVersions,
              );
              _setSyncStates[_setSyncStateKey(sessionEntityId, existing.id)]
                      ?.setTypeMetaJson =
                  setTypeMetaJson;
              final completionChanged =
                  existing.isCompleted != merged.isCompleted ||
                  existing.completedAt != merged.completedAt;
              if (existing.weightKg != merged.weightKg ||
                  existing.reps != merged.reps ||
                  existing.durationSeconds != durationSeconds ||
                  existing.rpeX10 != rpeX10 ||
                  completionChanged ||
                  existing.isWarmup != isWarmup ||
                  existing.setType != setType ||
                  existing.setTypeMetaJson != setTypeMetaJson ||
                  existing.bodyweightKg != bodyweightKg ||
                  existing.chainsKg != chainsKg ||
                  existing.distanceM != distanceM) {
                if (!existing.isCompleted && merged.isCompleted) {
                  _completedOnWatch.add(existing.id);
                }
                await _workoutsRepository.updateSet(
                  setId: existing.id,
                  weightKg: merged.weightKg,
                  reps: merged.reps,
                  durationSeconds: durationSeconds,
                  rpeX10: rpeX10,
                  clearRpe: rpeX10 == null,
                  isCompleted: completionChanged ? merged.isCompleted : null,
                  isWarmup: isWarmup,
                  setType: setType,
                  setTypeMetaJson: setTypeMetaJson,
                  clearSetTypeMetaJson: setTypeMetaJson == null,
                  bodyweightKg: bodyweightKg,
                  clearBodyweightKg: bodyweightKg == null,
                  chainsKg: chainsKg,
                  clearChainsKg: chainsKg == null,
                  distanceM: distanceM,
                  clearDistanceM: distanceM == null,
                  completedAt: completionChanged ? merged.completedAt : null,
                );
              }
            } else {
              // No wireId, or one the phone doesn't recognize — insert new
              // regardless of completed flag so planned/uncompleted sets sync.
              final newSetId = await _workoutsRepository.addSet(
                workoutExerciseId: workoutExerciseId,
                weightKg: weight,
                reps: reps,
                durationSeconds: durationSeconds,
                rpeX10: rpeX10,
                isCompleted: isCompleted,
                isWarmup: isWarmup,
                setType: setType,
                setTypeMetaJson: setTypeMetaJson,
                bodyweightKg: bodyweightKg,
                chainsKg: chainsKg,
                distanceM: distanceM,
                completedAt: completedAt,
              );
              if (isCompleted) _completedOnWatch.add(newSetId);
              _rememberWatchRow(
                sessionEntityId,
                setData['wireId'],
                'set_',
                newSetId,
              );
              if (tools != null) await _applyWatchTools(newSetId, tools);
              final rawPlans =
                  template['plannedSets'] as List<dynamic>? ?? const [];
              final planned = rawPlans
                  .whereType<Map>()
                  .where((p) => p['setIndex'] == (setData['setIndex'] ?? j))
                  .firstOrNull;
              if (planned != null) {
                await (_db.update(
                  _db.setEntries,
                )..where((t) => t.id.equals(newSetId))).write(
                  SetEntriesCompanion(
                    plannedRepsMin: Value(
                      (planned['targetRepsMin'] as num? ??
                              planned['targetReps'] as num?)
                          ?.toInt(),
                    ),
                    plannedRepsMax: Value(
                      (planned['targetRepsMax'] as num? ??
                              planned['targetRepsMin'] as num? ??
                              planned['targetReps'] as num?)
                          ?.toInt(),
                    ),
                    plannedWeightKg: Value(
                      (planned['targetWeightKg'] as num?)?.toDouble(),
                    ),
                    plannedRpeX10: Value(
                      planned['targetRpe'] == null
                          ? null
                          : ((planned['targetRpe'] as num) * 10).round(),
                    ),
                    plannedRir: Value((planned['targetRir'] as num?)?.toInt()),
                    plannedPercentOf1Rm: Value(
                      (planned['targetPercentOf1Rm'] as num?)?.toDouble(),
                    ),
                    plannedIntent: Value(planned['plannedIntent'] as String?),
                  ),
                );
              }
              _setSyncStates[_setSyncStateKey(
                sessionEntityId,
                newSetId,
              )] = _PhoneSetSyncState(
                weightKg: weight,
                reps: reps,
                isCompleted: isCompleted,
                completedAt: completedAt,
                setTypeMetaJson: setTypeMetaJson,
                versions: incomingVersions,
              );
            }
          }

          for (final s in existingSets) {
            if (!matchedSetIds.contains(s.id)) {
              await _workoutsRepository.deleteSet(s.id);
            }
          }
        }

        for (final e in existingExercises) {
          if (!matchedExerciseIds.contains(e.id)) {
            await _workoutsRepository.removeWorkoutExercise(e.id);
          }
        }
      });
      _persistSetSyncStates();
      _persistWatchRowIds();
    } catch (_) {
      _setSyncStates
        ..clear()
        ..addAll(stateBeforeApply);
      _watchRowIds
        ..clear()
        ..addAll(rowIdsBeforeApply);
      rethrow;
    }
  }

  /// Extracts the Drift row id embedded in a wire id of the form
  /// `'$prefix$id'` (e.g. `'exercise_42'`, `'set_7'`) — the format
  /// [pushActiveSessionToWatch] sends and the watch round-trips unmodified
  /// for rows it didn't originate. Returns null for anything else (missing,
  /// wrong type, wrong prefix, or a watch-minted id like `'watch_set_...'`),
  /// which callers correctly treat as "no match — this is new."
  int? _driftIdFromWireId(dynamic wireId, String prefix) {
    if (wireId is! String || !wireId.startsWith(prefix)) {
      return null;
    }
    return int.tryParse(wireId.substring(prefix.length));
  }

  void _captureCursor(Map<String, dynamic> data) {
    _lastCurrentExerciseIndex =
        (data['currentExerciseIndex'] as num?)?.toInt() ?? 0;
    _lastCurrentSetIndex = (data['currentSetIndex'] as num?)?.toInt() ?? 0;
  }

  Future<void> syncCatalogToWatch(List<ExerciseCatalogData> catalog) async {
    final list = [
      for (final item in catalog)
        {
          ..._templateJson(item),
          // The Apple Watch offers the same muscle first when swapping. Wear
          // OS has no room for it and does not read it.
          if (_sendsWatchFields) 'muscle': item.primaryMuscle,
        },
    ];
    await _wearSyncService.syncCatalog(jsonEncode(list));
  }

  /// The shape every exercise crosses the wire in.
  ///
  /// [catalogExerciseId] and [slug] are what let the watch hand an exercise
  /// back without the phone having to guess from a display name;
  /// `equipmentOptions` is the movement's real equipment list, so the watch
  /// prompt offers the same choices the phone sheet does instead of a
  /// hardcoded ten-item menu.
  ///
  /// Fields the watch parser already defaults are omitted rather than sent as
  /// their default. The full catalog crosses as a single Wearable DataItem,
  /// which is hard-capped at 100 KB — with 400+ rows, the constant
  /// `targetSets`/`prevWeight`/`prevReps` triple cost more than the identity
  /// fields it was crowding out.
  Map<String, dynamic> _templateJson(
    ExerciseCatalogData? item, {
    String? fallbackName,
    String? equipmentVariant,
  }) {
    final json = <String, dynamic>{
      if (item != null) 'catalogExerciseId': item.id,
      if (item?.slug != null) 'slug': item!.slug,
      if (item != null)
        'loggingMetric': effectiveLoggingMetric(
          exercise: item,
          equipmentVariant: equipmentVariant,
        ).id,
      if (item != null && isMachineAssistedPullup(item.slug))
        'loadIsAssistance': true,
      'name': item?.name ?? fallbackName ?? 'Exercise',
    };
    if (item != null) {
      final options = equipmentVariantsFor(item);
      // A single option is nothing to prompt about; the watch skips it either
      // way, so don't pay for the array.
      if (options.length > 1) {
        json['equipmentOptions'] = options;
      }
    }
    if (equipmentVariant != null) {
      json['equipmentVariant'] = equipmentVariant;
    }
    return json;
  }

  /// Pushes [session] to the watch.
  ///
  /// Pushes are serialized and coalesced: each one awaits several queries
  /// and used to run concurrently with the next. A slow push that had read a
  /// set *before* an edit could finish *after* the push carrying the edit —
  /// and because a value differing from the remembered one is stamped as a
  /// fresh local change, the stale weight went out with the newer stamp and
  /// the watch kept it. Now one push runs at a time (also never interleaved
  /// with an inbound apply), and a burst of edits collapses into one push of
  /// the latest state.
  Future<void> pushActiveSessionToWatch(WorkoutSessionData session) {
    if (_disposed) {
      return Future.value();
    }
    _queuedPush = session;
    return _pushDrain ??= _drainPushes();
  }

  Future<void> _drainPushes() async {
    try {
      while (!_disposed && _queuedPush != null) {
        final next = _queuedPush!;
        _queuedPush = null;
        final run = _remoteApplyQueue
            .catchError((_) {})
            .then((_) => _pushActiveSessionNow(next));
        _remoteApplyQueue = run.catchError((_) {});
        await run;
      }
    } finally {
      _pushDrain = null;
    }
  }

  Future<void> _pushActiveSessionNow(WorkoutSessionData session) async {
    if (_disposed || !await _isSessionStillActive(session.id)) {
      return;
    }
    final isStart = _lastSyncedSessionId != session.id;
    _lastSyncedSessionId = session.id;
    // Fallback only guards a theoretical pre-migration NULL race; every
    // session created after schema 22 has a sessionUuid.
    final entityId = session.sessionUuid ?? 'phone_session_${session.id}';
    _lastSyncedEntityId = entityId;
    _pushedEntityIds.add(entityId);

    try {
      final exercises = await _workoutsRepository
          .watchSessionExercises(session.id)
          .first;
      final catalog = await _db.select(_db.exerciseCatalog).get();

      final List<Map<String, dynamic>> exJsonList = [];
      final setsPerExercise = <List<SetEntryData>>[];

      if (_disposed) {
        return;
      }
      final weightFmt = _ref.read(weightFormatProvider);
      final wireIds = _wireIdsOf(entityId);
      String wireId(String prefix, int rowId) =>
          wireIds['$prefix$rowId'] ?? '$prefix$rowId';

      for (var i = 0; i < exercises.length; i++) {
        final ex = exercises[i];
        final catalogItem = catalog
            .where((c) => c.id == ex.exerciseId)
            .firstOrNull;

        final sets = await _workoutsRepository
            .watchSetsForWorkoutExercise(ex.id)
            .first;
        if (_disposed) {
          return;
        }
        final targets = catalogItem == null
            ? <int, WorkoutTarget>{}
            : await _ref
                  .read(workoutTargetsRepositoryProvider)
                  .resolve(
                    exercise: catalogItem,
                    workoutExercise: ex,
                    sets: sets,
                    goal: _ref.read(workoutProgressionGoalProvider),
                    nextMode:
                        _prefs.getString('performance_hint_mode') != 'last',
                  );
        final active = sets.where((s) => !s.isCompleted).firstOrNull;
        final firstTarget = targets[active?.id];
        final defaultHintWeight = firstTarget?.weightKg ?? 0.0;
        final defaultHintReps = firstTarget?.reps ?? 0;
        final defaultPriorWeight = 0.0;
        final defaultPriorReps = 0;
        final performanceHint = firstTarget == null
            ? null
            : (_prefs.getString('performance_hint_mode') == 'last'
                  ? 'Last: ${firstTarget.isAssistance ? 'Assistance ' : ''}${weightFmt.format(defaultHintWeight)} × $defaultHintReps'
                  : '${firstTarget.isAssistance ? 'Assistance ' : ''}${weightFmt.format(defaultHintWeight)} × $defaultHintReps');

        final List<Map<String, dynamic>> setsJsonList = [];

        for (var j = 0; j < sets.length; j++) {
          final setEntry = sets[j];
          final syncState = _stateForLocalSet(entityId, setEntry);
          // Recommendations live in plannedSets. Actual zero/blank values
          // must not become logged edits merely by travelling through the watch.
          final weight = setEntry.weightKg;
          final reps = setEntry.reps;

          final setJson = <String, dynamic>{
            'wireId': wireId('set_', setEntry.id),
            'setIndex': setEntry.setIndex,
            'weight': weight,
            'reps': reps,
            if (setEntry.durationSeconds != null)
              'durationSeconds': setEntry.durationSeconds,
            if (setEntry.distanceM != null) 'distanceM': setEntry.distanceM,
            'setType': normalizeWearSetType(setEntry.setType),
            'isWarmup': setEntry.isWarmup,
            'setTypeMetaJson': setEntry.setTypeMetaJson,
            'bodyweightKg': setEntry.bodyweightKg,
            'chainsKg': setEntry.chainsKg,
            'completed': setEntry.isCompleted,
            'completedAtEpochMs': setEntry.completedAt?.millisecondsSinceEpoch,
            'syncVersions': syncState.versions.toJson(),
          };
          if (setEntry.rpeX10 != null) {
            setJson['rpe'] = setEntry.rpeX10! / 10.0;
          }
          final tools = await _watchTools(setEntry.id);
          if (tools.isNotEmpty) setJson['tools'] = tools;
          setsJsonList.add(setJson);
        }

        setsPerExercise.add(sets);

        final plannedSetsJson = sets.map((setEntry) {
          final target = targets[setEntry.id];
          final tWeight = target?.weightKg;
          final tReps = target?.reps;
          final targetRpeVal = setEntry.plannedRpeX10 ?? target?.rpeX10;
          return {
            'wireId': wireId('set_', setEntry.id),
            'setIndex': setEntry.setIndex,
            'setType': normalizeWearSetType(setEntry.setType),
            'isWarmup': setEntry.isWarmup,
            'targetReps': tReps,
            'targetRepsMin': setEntry.plannedRepsMin,
            'targetRepsMax': setEntry.plannedRepsMax,
            'targetWeightKg': tWeight,
            if (targetRpeVal != null) 'targetRpe': targetRpeVal / 10.0,
            'targetRir': setEntry.plannedRir,
            'targetPercentOf1Rm': setEntry.plannedPercentOf1Rm,
            'plannedIntent': setEntry.plannedIntent,
            if (setEntry.durationSeconds != null)
              'durationSeconds': setEntry.durationSeconds,
            if (setEntry.distanceM != null)
              'targetDistanceM': setEntry.distanceM,
            'setTypeMetaJson': setEntry.setTypeMetaJson,
          };
        }).toList();

        exJsonList.add({
          'wireId': wireId('exercise_', ex.id),
          'supersetGroup': ex.supersetGroup,
          'template': {
            ..._templateJson(
              catalogItem,
              equipmentVariant: ex.equipmentVariant,
            ),
            'supersetGroup': ex.supersetGroup,
            'targetSets': sets.length,
            'prevWeight': defaultHintWeight > 0
                ? defaultHintWeight
                : defaultPriorWeight,
            'prevReps': defaultHintReps > 0
                ? defaultHintReps
                : defaultPriorReps,
            if (performanceHint != null) 'performanceHint': performanceHint,
            // Which grey line the phone shows above the sets, so the watch
            // labels its per-set hint "Next" or "Last" the same way.
            'hintMode': _prefs.getString('performance_hint_mode') == 'last'
                ? 'last'
                : 'next',
            'trainingMethod': ex.plannedTrainingMethod,
            if (ex.plannedWaveIndex != null && ex.plannedWaveCount != null)
              'waveLabel':
                  'Wave ${ex.plannedWaveIndex! + 1}/${ex.plannedWaveCount}',
            'prescriptionReason': ex.plannedPrescriptionWhy,
            'plannedSets': plannedSetsJson,
            ...await _watchExerciseFields(
              catalogItem,
              variant: ex.equipmentVariant,
              restSeconds: ex.targetRestSeconds,
            ),
          },
          'sets': setsJsonList,
        });
      }

      final templateName =
          (session.name != null && session.name!.trim().isNotEmpty)
          ? session.name!
          : 'Active Workout';

      if (exercises.isNotEmpty) {
        final idx = currentExerciseIndexFor(
          setsPerExercise,
          supersetGroups: [for (final e in exercises) e.supersetGroup],
        );
        final openSet = setsPerExercise[idx].indexWhere((s) => !s.isCompleted);
        _lastCurrentExerciseIndex = idx;
        _lastCurrentSetIndex = openSet >= 0 ? openSet : 0;
      }

      final Map<String, dynamic> sessionPayload = {
        'healthExport': await _appleHealthExport(entityId),
        'template': {
          'id': 'phone_session',
          'name': templateName,
          'exercises': exJsonList.map((e) => e['template']).toList(),
        },
        'currentExerciseIndex': _lastCurrentExerciseIndex,
        'currentSetIndex': _lastCurrentSetIndex,
        'startedAtEpochMs': session.startedAt.millisecondsSinceEpoch,
        ..._watchSettingsFields(),
        if (_sendsWatchFields) 'swaps': await _watchSwaps(session.id, catalog),
        'exercises': exJsonList,
      };

      final sessionJson = WearSyncEnvelope.wrap(
        entity: wearSyncEntityActiveWorkout,
        entityId: entityId,
        revision: _revisionAllocator.next(),
        origin: wearSyncOriginPhone,
        payload: sessionPayload,
      ).encode();

      // Checked again: building the payload takes long enough for the workout
      // to be finished meanwhile, and sending it then restarts it on the watch.
      if (_disposed || !await _isSessionStillActive(session.id)) {
        return;
      }
      await _wearSyncService.syncActiveSession(sessionJson, isStart: isStart);
    } catch (e, st) {
      debugPrint('Failed to push active session to watch: $e\n$st');
    }
  }
}

class _ResolvedPhoneSet {
  const _ResolvedPhoneSet({
    required this.weightKg,
    required this.reps,
    required this.isCompleted,
    required this.completedAt,
  });

  final double weightKg;
  final int reps;
  final bool isCompleted;
  final DateTime? completedAt;
}

/// The phone's durable mirror of the winning values and their field stamps.
/// It lives in preferences rather than in the workout schema so existing
/// sessions upgrade safely and an app restart cannot turn an old watch
/// delivery into a fresh local change.
class _PhoneSetSyncState {
  _PhoneSetSyncState({
    required this.weightKg,
    required this.reps,
    required this.isCompleted,
    required this.completedAt,
    this.setTypeMetaJson,
    required this.versions,
  });

  double weightKg;
  int reps;
  bool isCompleted;
  DateTime? completedAt;
  String? setTypeMetaJson;
  WearSetSyncVersions versions;

  _PhoneSetSyncState copy() => _PhoneSetSyncState(
    weightKg: weightKg,
    reps: reps,
    isCompleted: isCompleted,
    completedAt: completedAt,
    setTypeMetaJson: setTypeMetaJson,
    versions: versions,
  );

  Map<String, Object?> toJson() => {
    'weightKg': weightKg,
    'reps': reps,
    'isCompleted': isCompleted,
    'setTypeMetaJson': setTypeMetaJson,
    'completedAtEpochMs': completedAt?.millisecondsSinceEpoch,
    'versions': versions.toJson(),
  };

  static _PhoneSetSyncState? fromJson(Object? raw) {
    if (raw is! Map) {
      return null;
    }
    final weight = (raw['weightKg'] as num?)?.toDouble();
    final reps = (raw['reps'] as num?)?.toInt();
    final completed = raw['isCompleted'] as bool?;
    if (weight == null || reps == null || completed == null) {
      return null;
    }
    final fallback = WearSyncStamp(revision: 0, origin: wearSyncOriginPhone);
    final completedAtEpochMs = (raw['completedAtEpochMs'] as num?)?.toInt();
    return _PhoneSetSyncState(
      weightKg: weight,
      reps: reps,
      isCompleted: completed,
      setTypeMetaJson: raw['setTypeMetaJson'] as String?,
      completedAt: completedAtEpochMs == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(completedAtEpochMs),
      versions: WearSetSyncVersions.fromJson(
        raw['versions'],
        fallback: fallback,
      ),
    );
  }
}

/// A set target as the watch wants it, independent of whether it came from a
/// saved template row or a resolved program day.
class _WearSetTarget {
  const _WearSetTarget({
    required this.order,
    required this.wireId,
    required this.setType,
    required this.isWarmup,
    this.setTypeMetaJson,
    this.targetReps,
    this.targetRepsMin,
    this.targetRepsMax,
    this.targetWeightKg,
    this.rpeX10,
    this.percentOf1Rm,
  });

  final int order;
  final String wireId;
  final String setType;
  final String? setTypeMetaJson;
  final int? targetReps;
  final int? targetRepsMin;
  final int? targetRepsMax;
  final double? targetWeightKg, percentOf1Rm;
  final int? rpeX10;
  final bool isWarmup;
}
