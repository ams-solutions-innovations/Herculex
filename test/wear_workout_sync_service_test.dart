import 'package:drift/drift.dart' show Value;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/nutrition/data/wear_sync_contract.dart';
import 'package:herculex/features/nutrition/data/wear_sync_service.dart';
import 'package:herculex/features/workouts/data/wear_workout_sync_service.dart';
import 'package:herculex/features/workouts/data/workouts_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'support/test_database.dart';

/// Regression tests for the Phase 2 fixes in
/// docs/wear-sync-race-conditions-remediation-plan-2026-08-11.md:
/// transactional session apply (ENG-06), dedupe committed only after a
/// successful apply (ENG-07/10/12), and the remote-apply queue no longer
/// poisoning itself on a failed apply (ENG-06/19).
///
/// [WearWorkoutSyncService]'s watch-event handlers are private, so these
/// tests drive them the same way the production native host does: through
/// the [WearSyncService] platform channel, which dispatches to whichever
/// handler the constructor registered. Handler bodies run un-awaited by the
/// dispatcher, so [pumpEventQueue] is used to let their internal awaits
/// (Drift I/O) settle before asserting.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const codec = StandardMethodCodec();
  final wearBinding = TestDefaultBinaryMessengerBinding.instance;

  Future<void> emitWorkoutUpdated(String sessionJson) {
    return wearBinding.defaultBinaryMessenger.handlePlatformMessage(
      WearSyncService.channelName,
      codec.encodeMethodCall(
        MethodCall('onWatchWorkoutUpdated', {'session_json': sessionJson}),
      ),
      (_) {},
    );
  }

  Future<void> emitWorkoutStarted(
    String sessionJson, {
    bool jumpToWorkout = false,
  }) {
    return wearBinding.defaultBinaryMessenger.handlePlatformMessage(
      WearSyncService.channelName,
      codec.encodeMethodCall(
        MethodCall('onWatchWorkoutStarted', {
          'session_json': sessionJson,
          'jump_to_workout': jumpToWorkout,
        }),
      ),
      (_) {},
    );
  }

  Future<void> emitWorkoutEnded(String? entityId, {bool isDiscard = false}) {
    return wearBinding.defaultBinaryMessenger.handlePlatformMessage(
      WearSyncService.channelName,
      codec.encodeMethodCall(
        MethodCall('onWatchWorkoutEnded', {
          'entityId': entityId,
          'isDiscard': isDiscard,
        }),
      ),
      (_) {},
    );
  }

  late AppDatabase db;
  late WorkoutsRepository repo;
  late ProviderContainer container;

  final dispatchedCalls = <MethodCall>[];

  setUp(() async {
    dispatchedCalls.clear();
    WearSyncService.resetForTesting();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel(WearSyncService.channelName),
          (call) async {
            dispatchedCalls.add(call);
            return null;
          },
        );

    // Required once WearWorkoutSyncService's constructor reads
    // sharedPreferencesProvider to build its persisted WearRevisionAllocator
    // (Phase 1b) — without this override every test in this file throws
    // UnimplementedError before it even gets to exercise anything.
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    db = await openTestDatabase();
    repo = WorkoutsRepository(db, const SystemClock());
    container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        appDatabaseProvider.overrideWithValue(db),
      ],
    );
  });

  tearDown(() async {
    container.dispose();
    await db.close();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel(WearSyncService.channelName),
          null,
        );
    WearSyncService.resetForTesting();
  });

  Ref readRef() {
    final refProvider = Provider<Ref>((ref) => ref);
    return container.read(refProvider);
  }

  // Constructing the service wires WearSyncService.onWatchWorkoutUpdated to
  // this instance's handler as a side effect — the returned value only
  // needs to be kept alive for the duration of the test.
  WearWorkoutSyncService buildService() {
    final service = WearWorkoutSyncService(
      repo,
      WearSyncService(),
      db,
      readRef(),
    );
    addTearDown(service.dispose);
    return service;
  }

  Future<int> createExercise(String name) {
    return db
        .into(db.exerciseCatalog)
        .insert(
          ExerciseCatalogCompanion.insert(
            name: name,
            primaryMuscle: 'Chest',
            equipment: 'Dumbbell',
            mechanics: 'compound',
            force: 'push',
            plane: 'horizontal',
          ),
        );
  }

  String workoutEnvelopeJson({
    required String entityId,
    required int revision,
    required List<Map<String, dynamic>> exercises,
    int updatedAtEpochMs = 1000,
    String? templateId,
  }) {
    return WearSyncEnvelope.wrap(
      entity: wearSyncEntityActiveWorkout,
      entityId: entityId,
      revision: revision,
      origin: wearSyncOriginWatch,
      updatedAtEpochMs: updatedAtEpochMs,
      payload: {
        if (templateId != null) 'template': {'id': templateId},
        'currentExerciseIndex': 0,
        'currentSetIndex': 0,
        'exercises': exercises,
      },
    ).encode();
  }

  Map<String, dynamic> validExercise(int catalogExerciseId, String name) {
    return {
      'template': {'catalogExerciseId': catalogExerciseId, 'name': name},
      'sets': [
        {'weight': 40, 'reps': 8, 'completed': true},
      ],
    };
  }

  Map<String, dynamic> exerciseWithMalformedSets(
    int catalogExerciseId,
    String name,
  ) {
    return {
      'template': {'catalogExerciseId': catalogExerciseId, 'name': name},
      // 'sets' must decode as a List — a String here forces a TypeError
      // partway through _syncSessionStateToDrift's exercise loop.
      'sets': 'not-a-list',
    };
  }

  test(
    'watch scheduled start links the exact occurrence and finish marks it done',
    () async {
      buildService();
      final exerciseId = await createExercise('Scheduled Press');
      final program = await db
          .into(db.programs)
          .insert(ProgramsCompanion.insert(name: 'Watch program'));
      final week = await db
          .into(db.programWeeks)
          .insert(
            ProgramWeeksCompanion.insert(programId: program, weekIndex: 0),
          );
      final day = await db
          .into(db.programDays)
          .insert(
            ProgramDaysCompanion.insert(
              programWeekId: week,
              dayOfWeek: 1,
              name: 'Press',
            ),
          );
      final scheduleId = await db
          .into(db.scheduledWorkouts)
          .insert(
            ScheduledWorkoutsCompanion.insert(
              programId: Value(program),
              programDayId: Value(day),
              dateIso: '2026-10-21',
            ),
          );
      final payload = workoutEnvelopeJson(
        entityId: 'watch-scheduled',
        revision: 1,
        templateId: 'scheduled_$scheduleId',
        exercises: [validExercise(exerciseId, 'Scheduled Press')],
      );
      await emitWorkoutStarted(payload);
      await pumpEventQueue(times: 100);
      final session = await repo.watchActiveSession().first;
      final schedule = await (db.select(
        db.scheduledWorkouts,
      )..where((s) => s.id.equals(scheduleId))).getSingle();
      expect(session, isNotNull);
      expect(schedule.completedSessionId, session!.id);
      expect(schedule.status, 'in_progress');
      await emitWorkoutEnded('watch-scheduled');
      await pumpEventQueue(times: 100);
      expect(
        (await (db.select(
          db.scheduledWorkouts,
        )..where((s) => s.id.equals(scheduleId))).getSingle()).status,
        'done',
      );
    },
  );

  test(
    'a stale watch tile cannot reopen a skipped scheduled workout',
    () async {
      buildService();
      final program = await db
          .into(db.programs)
          .insert(ProgramsCompanion.insert(name: 'Stale watch program'));
      final week = await db
          .into(db.programWeeks)
          .insert(
            ProgramWeeksCompanion.insert(programId: program, weekIndex: 0),
          );
      final day = await db
          .into(db.programDays)
          .insert(
            ProgramDaysCompanion.insert(
              programWeekId: week,
              dayOfWeek: 1,
              name: 'Skipped',
            ),
          );
      final scheduleId = await db
          .into(db.scheduledWorkouts)
          .insert(
            ScheduledWorkoutsCompanion.insert(
              programId: Value(program),
              programDayId: Value(day),
              dateIso: '2026-10-21',
              status: const Value('skipped'),
            ),
          );
      final existing = await repo.startSession(sessionUuid: 'phone-kept');
      await emitWorkoutStarted(
        workoutEnvelopeJson(
          entityId: 'stale-watch',
          revision: 1,
          templateId: 'scheduled_$scheduleId',
          exercises: [],
        ),
      );
      await pumpEventQueue(times: 100);
      expect((await repo.watchActiveSession().first)!.id, existing);
      expect((await db.select(db.workoutSessions).get()), hasLength(1));
      expect(
        (await (db.select(
          db.scheduledWorkouts,
        )..where((s) => s.id.equals(scheduleId))).getSingle()).status,
        'skipped',
      );
    },
  );

  test(
    'disposing watch sync removes its callbacks and cancels pending pushes',
    () async {
      final service = buildService();
      service.dispose();
      expect(WearSyncService.onWatchWorkoutStarted, isNull);
      expect(WearSyncService.onWatchWorkoutUpdated, isNull);
      final sessionId = await repo.startSession(sessionUuid: 'disposed-sync');
      final session = await (db.select(
        db.workoutSessions,
      )..where((s) => s.id.equals(sessionId))).getSingle();
      service.scheduleOutboundSync(session);
      await pumpEventQueue();
      expect(
        dispatchedCalls.where((c) => c.method == 'syncActiveSession'),
        isEmpty,
      );
    },
  );

  test(
    'a malformed exercise mid-payload rolls back the whole apply (transactional)',
    () async {
      buildService();
      // Phase 1 apply-time gating rejects an update whose entityId doesn't
      // match the phone's active session, so the session must be started
      // with the same entityId the incoming envelope carries.
      final sessionId = await repo.startSession(sessionUuid: 'watch-session-1');
      final exerciseId = await createExercise('Bench Press');

      final badPayload = workoutEnvelopeJson(
        entityId: 'watch-session-1',
        revision: 1,
        exercises: [
          // First exercise is fully valid and would, without a transaction,
          // be durably written before the second exercise's malformed
          // 'sets' field throws.
          validExercise(exerciseId, 'Bench Press'),
          exerciseWithMalformedSets(exerciseId, 'Bench Press'),
        ],
      );

      await emitWorkoutUpdated(badPayload);
      await pumpEventQueue();

      final exercises = await repo.watchSessionExercises(sessionId).first;
      expect(
        exercises,
        isEmpty,
        reason:
            'the whole apply must roll back — the first exercise must not '
            'be left durably written while the second one failed',
      );
    },
  );

  test('a failed apply does not poison dedupe — retrying the same revision '
      'after a failure still applies', () async {
    buildService();
    final exerciseId = await createExercise('Bench Press');

    // First delivery: revision 1, payload fails partway through
    // (malformed 'sets'), so _syncSessionStateToDrift throws and the
    // whole session apply is rolled back by the Phase 2 transaction fix.
    final failingPayload = workoutEnvelopeJson(
      entityId: 'watch-session-2',
      revision: 1,
      exercises: [exerciseWithMalformedSets(exerciseId, 'Bench Press')],
    );
    await emitWorkoutUpdated(failingPayload);
    await pumpEventQueue();

    final sessionAfterFailure = await repo.watchActiveSession().first;
    expect(
      sessionAfterFailure,
      isNotNull,
      reason: 'startSession() itself is not part of the failed transaction',
    );
    expect(
      await repo.watchSessionExercises(sessionAfterFailure!.id).first,
      isEmpty,
    );

    // Second delivery: the exact same entityId + revision, this time with
    // a valid payload. Before the Phase 2 fix, WearDedupeState committed
    // the revision on the first (failed) attempt's check alone, so this
    // retry would have been silently ignored as a stale duplicate and
    // never actually applied.
    final retryPayload = workoutEnvelopeJson(
      entityId: 'watch-session-2',
      revision: 1,
      exercises: [validExercise(exerciseId, 'Bench Press')],
    );
    await emitWorkoutUpdated(retryPayload);
    await pumpEventQueue();

    final exercisesAfterRetry = await repo
        .watchSessionExercises(sessionAfterFailure.id)
        .first;
    expect(
      exercisesAfterRetry,
      hasLength(1),
      reason: 'the retried revision must actually be applied, not dropped',
    );
  });

  test('two updates delivered back-to-back without awaiting between them both '
      'apply, in order (Phase 5 — echo-guard flag owned by the queue itself, '
      'not each caller\'s own finally block)', () async {
    buildService();
    final exerciseId = await createExercise('Bench Press');

    final first = workoutEnvelopeJson(
      entityId: 'session-echo-guard',
      revision: 1,
      exercises: [validExercise(exerciseId, 'Bench Press')],
    );
    final second = workoutEnvelopeJson(
      entityId: 'session-echo-guard',
      revision: 2,
      exercises: [
        validExercise(exerciseId, 'Bench Press'),
        validExercise(exerciseId, 'Bench Press'),
      ],
    );

    // Deliberately not awaited between them, mirroring how the platform
    // channel dispatcher actually drives these handlers in production
    // (un-awaited, see this file's own doc comment) — this is exactly the
    // interleaving window the echo-guard fix targets: the second call's
    // queued closure gets chained onto _remoteApplyQueue while the first
    // is still in flight, before the first caller's own `try/catch` has
    // had a chance to return.
    final firstFuture = emitWorkoutUpdated(first);
    final secondFuture = emitWorkoutUpdated(second);
    await Future.wait([firstFuture, secondFuture]);
    await pumpEventQueue();

    final session = await repo.watchActiveSession().first;
    expect(session, isNotNull);
    expect(
      await repo.watchSessionExercises(session!.id).first,
      hasLength(2),
      reason:
          'both updates must apply, strictly in order, ending on '
          'revision 2\'s two-exercise payload',
    );
  });

  test('a failed apply does not poison the remote-apply queue — a later '
      'update still applies', () async {
    buildService();

    // Not valid JSON at all — throws inside _decodeWorkoutEnvelope, which
    // runs as the very first line inside the queued apply closure. Before
    // the Phase 2 fix, this alone was enough to leave _remoteApplyQueue
    // permanently errored, silently dropping every later watch update.
    await emitWorkoutUpdated('not valid json {{{');
    await pumpEventQueue();

    final exerciseId = await createExercise('Bench Press');
    final goodPayload = workoutEnvelopeJson(
      entityId: 'watch-session-3',
      revision: 1,
      exercises: [validExercise(exerciseId, 'Bench Press')],
    );
    await emitWorkoutUpdated(goodPayload);
    await pumpEventQueue();

    final session = await repo.watchActiveSession().first;
    expect(
      session,
      isNotNull,
      reason: 'the update after the malformed one must still be applied',
    );
    expect(await repo.watchSessionExercises(session!.id).first, hasLength(1));
  });

  test(
    'an update for a different entityId than the active session is ignored '
    '— the active session is left unmutated (Phase 1a apply-time gating)',
    () async {
      buildService();
      final sessionId = await repo.startSession(sessionUuid: 'session-a');
      final exerciseId = await createExercise('Bench Press');

      final updateForOtherSession = workoutEnvelopeJson(
        entityId: 'session-b',
        revision: 1,
        exercises: [validExercise(exerciseId, 'Bench Press')],
      );
      await emitWorkoutUpdated(updateForOtherSession);
      await pumpEventQueue();

      final activeSession = await repo.watchActiveSession().first;
      expect(
        activeSession?.id,
        sessionId,
        reason: 'the mismatched update must not end/replace session A',
      );
      expect(
        await repo.watchSessionExercises(sessionId).first,
        isEmpty,
        reason: 'the mismatched update must not be applied to session A',
      );
    },
  );

  test('an ended event with a non-matching entityId does not end the active '
      'session (Phase 1a apply-time gating)', () async {
    buildService();
    await repo.startSession(sessionUuid: 'session-a');

    await emitWorkoutEnded('some-other-session-uuid');
    await pumpEventQueue();

    expect(
      await repo.watchActiveSession().first,
      isNotNull,
      reason: 'a mismatched entityId must not end session A',
    );
  });

  test(
    'an ended event with the matching entityId ends the active session',
    () async {
      buildService();
      await repo.startSession(sessionUuid: 'session-a');

      await emitWorkoutEnded('session-a');
      await pumpEventQueue();

      expect(await repo.watchActiveSession().first, isNull);
    },
  );

  test('final snapshot is applied before watch workout ends', () async {
    buildService();
    final exerciseId = await createExercise('Bench Press');
    final sessionId = await repo.startSession(
      sessionUuid: 'finish-with-snapshot',
    );
    await emitWorkoutUpdated(
      workoutEnvelopeJson(
        entityId: 'finish-with-snapshot',
        revision: 1,
        exercises: [validExercise(exerciseId, 'Bench Press')],
      ),
    );
    await emitWorkoutEnded('finish-with-snapshot');
    await pumpEventQueue(times: 40);
    expect(await repo.watchActiveSession().first, isNull);
    final exercises = await repo.watchSessionExercises(sessionId).first;
    expect(exercises, hasLength(1));
    expect(
      (await repo.watchSetsForWorkoutExercise(exercises.single.id).first)
          .single
          .reps,
      8,
    );
    expect(
      dispatchedCalls.any((call) => call.method == 'markWatchWorkoutEnded'),
      isTrue,
    );
  });

  test('a delayed start cannot replace a different active workout', () async {
    buildService();
    final activeId = await repo.startSession(sessionUuid: 'current');
    final exerciseId = await createExercise('Bench Press');
    await emitWorkoutStarted(
      workoutEnvelopeJson(
        entityId: 'old',
        revision: 1,
        exercises: [validExercise(exerciseId, 'Bench Press')],
      ),
    );
    await pumpEventQueue();
    expect((await repo.watchActiveSession().first)?.id, activeId);
  });

  test('a delayed update cannot recreate a completed workout', () async {
    buildService();
    final id = await repo.startSession(sessionUuid: 'completed');
    await repo.endSession(id);
    final exerciseId = await createExercise('Bench Press');
    await emitWorkoutUpdated(
      workoutEnvelopeJson(
        entityId: 'completed',
        revision: 1,
        exercises: [validExercise(exerciseId, 'Bench Press')],
      ),
    );
    await pumpEventQueue();
    expect(await repo.watchActiveSession().first, isNull);
  });

  test('a started-event redelivery with the same UUID applies in place instead '
      'of destroying and recreating the session', () async {
    buildService();
    final exerciseId = await createExercise('Bench Press');

    final firstStart = workoutEnvelopeJson(
      entityId: 'session-a',
      revision: 1,
      exercises: [validExercise(exerciseId, 'Bench Press')],
    );
    await emitWorkoutStarted(firstStart);
    await pumpEventQueue();

    final firstSession = await repo.watchActiveSession().first;
    expect(firstSession, isNotNull);

    final redelivery = workoutEnvelopeJson(
      entityId: 'session-a',
      revision: 2,
      exercises: [
        validExercise(exerciseId, 'Bench Press'),
        validExercise(exerciseId, 'Bench Press'),
      ],
    );
    await emitWorkoutStarted(redelivery);
    await pumpEventQueue();

    final secondSession = await repo.watchActiveSession().first;
    expect(
      secondSession?.id,
      firstSession!.id,
      reason:
          'redelivery of the same session UUID must apply in place, not '
          'end and recreate the session under a new local id',
    );
    expect(
      await repo.watchSessionExercises(secondSession!.id).first,
      hasLength(2),
    );
  });

  // ── Phase 3: ID-based exercise/set reconciliation ───────────────────────
  //
  // These mirror the wireId round trip the real watch now performs (see the
  // Kotlin-side ActiveExercise.wireId / LoggedSet.wireId additions): the
  // phone sends 'exercise_<driftId>' / 'set_<driftId>' wireIds on its own
  // pushes, and the watch echoes them back unmodified for rows it didn't
  // originate. A wireId the phone doesn't recognize (missing, or a
  // watch-minted 'watch_...' one) is always a genuinely new row.

  Map<String, dynamic> exerciseWithWireId(
    int catalogExerciseId,
    String name, {
    String? wireId,
    List<Map<String, dynamic>> sets = const [
      {'weight': 40, 'reps': 8, 'completed': true},
    ],
  }) {
    return {
      'wireId': ?wireId,
      'template': {'catalogExerciseId': catalogExerciseId, 'name': name},
      'sets': sets,
    };
  }

  Map<String, dynamic> setWithWireId({
    required double weight,
    required int reps,
    String? wireId,
    bool completed = true,
  }) {
    return {
      'wireId': ?wireId,
      'weight': weight,
      'reps': reps,
      'completed': completed,
    };
  }

  test('deleting the first exercise of three (ID-based) leaves the other two '
      'with their original row identity, not shifted/corrupted', () async {
    buildService();
    final exerciseA = await createExercise('Bench Press');
    final exerciseB = await createExercise('Squat');
    final exerciseC = await createExercise('Deadlift');

    final firstPayload = workoutEnvelopeJson(
      entityId: 'session-p3-1',
      revision: 1,
      exercises: [
        exerciseWithWireId(exerciseA, 'Bench Press'),
        exerciseWithWireId(exerciseB, 'Squat'),
        exerciseWithWireId(exerciseC, 'Deadlift'),
      ],
    );
    await emitWorkoutUpdated(firstPayload);
    await pumpEventQueue();

    final session = await repo.watchActiveSession().first;
    final rowsAfterFirst = await repo.watchSessionExercises(session!.id).first;
    expect(rowsAfterFirst, hasLength(3));
    final bId = rowsAfterFirst.firstWhere((r) => r.exerciseId == exerciseB).id;
    final cId = rowsAfterFirst.firstWhere((r) => r.exerciseId == exerciseC).id;

    // Watch deletes the first exercise (Bench Press) and echoes back the
    // phone-assigned wireIds for the two that remain.
    final secondPayload = workoutEnvelopeJson(
      entityId: 'session-p3-1',
      revision: 2,
      exercises: [
        exerciseWithWireId(exerciseB, 'Squat', wireId: 'exercise_$bId'),
        exerciseWithWireId(exerciseC, 'Deadlift', wireId: 'exercise_$cId'),
      ],
    );
    await emitWorkoutUpdated(secondPayload);
    await pumpEventQueue();

    final rowsAfterSecond = await repo.watchSessionExercises(session.id).first;
    expect(
      rowsAfterSecond.map((r) => r.id).toSet(),
      {bId, cId},
      reason:
          'Squat and Deadlift must keep their original row identity — '
          'positional matching would have substituted Squat\'s row into '
          'Bench Press\'s slot, substituted Deadlift\'s row into Squat\'s '
          'slot, and deleted the real Deadlift row entirely',
    );
  });

  test('a matching wireId with a different exercise substitutes in place '
      '(row identity preserved)', () async {
    buildService();
    final exerciseA = await createExercise('Bench Press');
    final exerciseB = await createExercise('Squat');

    final firstPayload = workoutEnvelopeJson(
      entityId: 'session-p3-2',
      revision: 1,
      exercises: [exerciseWithWireId(exerciseA, 'Bench Press')],
    );
    await emitWorkoutUpdated(firstPayload);
    await pumpEventQueue();

    final session = await repo.watchActiveSession().first;
    final originalRowId =
        (await repo.watchSessionExercises(session!.id).first).single.id;

    final substitutionPayload = workoutEnvelopeJson(
      entityId: 'session-p3-2',
      revision: 2,
      exercises: [
        exerciseWithWireId(
          exerciseB,
          'Squat',
          wireId: 'exercise_$originalRowId',
        ),
      ],
    );
    await emitWorkoutUpdated(substitutionPayload);
    await pumpEventQueue();

    final rowsAfter = await repo.watchSessionExercises(session.id).first;
    expect(rowsAfter, hasLength(1));
    expect(
      rowsAfter.single.id,
      originalRowId,
      reason: 'a matching wireId is a substitution, not a delete+insert',
    );
    expect(rowsAfter.single.exerciseId, exerciseB);
  });

  test('an unrecognized wireId with a different exercise is a delete+insert, '
      'not a substitution (row identity changes) — the explicit slot-id '
      'signal the plan calls for, not positional coincidence', () async {
    buildService();
    final exerciseA = await createExercise('Bench Press');
    final exerciseB = await createExercise('Squat');

    final firstPayload = workoutEnvelopeJson(
      entityId: 'session-p3-3',
      revision: 1,
      exercises: [exerciseWithWireId(exerciseA, 'Bench Press')],
    );
    await emitWorkoutUpdated(firstPayload);
    await pumpEventQueue();

    final session = await repo.watchActiveSession().first;
    final originalRowId =
        (await repo.watchSessionExercises(session!.id).first).single.id;

    final replacementPayload = workoutEnvelopeJson(
      entityId: 'session-p3-3',
      revision: 2,
      exercises: [
        exerciseWithWireId(
          exerciseB,
          'Squat',
          wireId: 'watch_exercise_brand-new',
        ),
      ],
    );
    await emitWorkoutUpdated(replacementPayload);
    await pumpEventQueue();

    final rowsAfter = await repo.watchSessionExercises(session.id).first;
    expect(rowsAfter, hasLength(1));
    expect(
      rowsAfter.single.id,
      isNot(originalRowId),
      reason:
          'an unrecognized wireId must not be mistaken for the slot the '
          'old exercise vacated',
    );
    expect(rowsAfter.single.exerciseId, exerciseB);
  });

  test('deleting the middle set of three (ID-based) leaves the other two sets '
      'with their original identity and data', () async {
    buildService();
    final exerciseA = await createExercise('Bench Press');

    final firstPayload = workoutEnvelopeJson(
      entityId: 'session-p3-4',
      revision: 1,
      exercises: [
        exerciseWithWireId(
          exerciseA,
          'Bench Press',
          sets: [
            setWithWireId(weight: 10, reps: 8),
            setWithWireId(weight: 20, reps: 8),
            setWithWireId(weight: 30, reps: 8),
          ],
        ),
      ],
    );
    await emitWorkoutUpdated(firstPayload);
    await pumpEventQueue();

    final session = await repo.watchActiveSession().first;
    final workoutExerciseId =
        (await repo.watchSessionExercises(session!.id).first).single.id;
    final setsAfterFirst = await repo
        .watchSetsForWorkoutExercise(workoutExerciseId)
        .first;
    expect(setsAfterFirst, hasLength(3));
    final set1Id = setsAfterFirst[0].id;
    final set3Id = setsAfterFirst[2].id;

    // Watch deletes the middle set and echoes back the phone-assigned
    // wireIds for the exercise and the two sets that remain.
    final secondPayload = workoutEnvelopeJson(
      entityId: 'session-p3-4',
      revision: 2,
      exercises: [
        exerciseWithWireId(
          exerciseA,
          'Bench Press',
          wireId: 'exercise_$workoutExerciseId',
          sets: [
            setWithWireId(weight: 10, reps: 8, wireId: 'set_$set1Id'),
            setWithWireId(weight: 30, reps: 8, wireId: 'set_$set3Id'),
          ],
        ),
      ],
    );
    await emitWorkoutUpdated(secondPayload);
    await pumpEventQueue();

    final setsAfterSecond = await repo
        .watchSetsForWorkoutExercise(workoutExerciseId)
        .first;
    expect(
      setsAfterSecond.map((s) => s.id).toSet(),
      {set1Id, set3Id},
      reason:
          'the surviving sets must keep their original row identity — '
          'positional matching would have overwritten the second set\'s '
          'row with the third set\'s weight and deleted the real third '
          'set',
    );
    expect(setsAfterSecond.map((s) => s.weightKg).toList(), [10.0, 30.0]);
  });

  test('inserting a new set in the middle of the list does not disturb the '
      'existing sets around it', () async {
    buildService();
    final exerciseA = await createExercise('Bench Press');

    final firstPayload = workoutEnvelopeJson(
      entityId: 'session-p3-5',
      revision: 1,
      exercises: [
        exerciseWithWireId(
          exerciseA,
          'Bench Press',
          sets: [
            setWithWireId(weight: 10, reps: 8),
            setWithWireId(weight: 30, reps: 8),
          ],
        ),
      ],
    );
    await emitWorkoutUpdated(firstPayload);
    await pumpEventQueue();

    final session = await repo.watchActiveSession().first;
    final workoutExerciseId =
        (await repo.watchSessionExercises(session!.id).first).single.id;
    final setsAfterFirst = await repo
        .watchSetsForWorkoutExercise(workoutExerciseId)
        .first;
    final set1Id = setsAfterFirst[0].id;
    final set2Id = setsAfterFirst[1].id;

    // Watch inserts a new set between the two existing ones and echoes
    // back the phone-assigned wireIds for the two originals.
    final secondPayload = workoutEnvelopeJson(
      entityId: 'session-p3-5',
      revision: 2,
      exercises: [
        exerciseWithWireId(
          exerciseA,
          'Bench Press',
          wireId: 'exercise_$workoutExerciseId',
          sets: [
            setWithWireId(weight: 10, reps: 8, wireId: 'set_$set1Id'),
            setWithWireId(weight: 20, reps: 8, wireId: 'watch_set_new'),
            setWithWireId(weight: 30, reps: 8, wireId: 'set_$set2Id'),
          ],
        ),
      ],
    );
    await emitWorkoutUpdated(secondPayload);
    await pumpEventQueue();

    final setsAfterSecond = await repo
        .watchSetsForWorkoutExercise(workoutExerciseId)
        .first;
    expect(setsAfterSecond, hasLength(3));
    final byId = {for (final s in setsAfterSecond) s.id: s};
    expect(byId[set1Id]?.weightKg, 10.0);
    expect(byId[set2Id]?.weightKg, 30.0);
    final newSet = setsAfterSecond.firstWhere(
      (s) => s.id != set1Id && s.id != set2Id,
    );
    expect(newSet.weightKg, 20.0);
  });

  test(
    'pushActiveSessionToWatch sets hasActiveSyncedSession and notifySessionEnded dispatches endWorkoutOnWatch',
    () async {
      final service = buildService();
      expect(service.hasActiveSyncedSession, isFalse);

      final sessionId = await repo.startSession(
        sessionUuid: 'test-session-uuid-1',
      );
      final session = await repo.watchSession(sessionId).first;

      await service.pushActiveSessionToWatch(session);
      await pumpEventQueue();

      expect(service.hasActiveSyncedSession, isTrue);

      await service.notifySessionEnded();
      await pumpEventQueue();

      expect(service.hasActiveSyncedSession, isFalse);

      final endCalls = dispatchedCalls
          .where((c) => c.method == 'endWorkoutOnWatch')
          .toList();
      expect(endCalls, hasLength(1));
      expect(endCalls.first.arguments, {'entity_id': 'test-session-uuid-1'});
    },
  );

  List<String> sessionCalls() => [
    for (final call in dispatchedCalls)
      if (call.method == 'syncActiveSession' ||
          call.method == 'endWorkoutOnWatch')
        call.method,
  ];

  test('a push holding a snapshot of a finished session sends nothing, so it '
      'cannot restart the workout on the watch', () async {
    final service = buildService();
    final sessionId = await repo.startSession(sessionUuid: 'finished-uuid');
    // The row as it was while still active: what a queued push carries.
    final stale = await repo.watchSession(sessionId).first;
    await repo.endSession(sessionId);

    await service.pushActiveSessionToWatch(stale);
    await pumpEventQueue();

    expect(sessionCalls(), isEmpty);
    expect(service.hasActiveSyncedSession, isFalse);
  });

  test('a session end is the last thing sent when it races a push', () async {
    final service = buildService();
    final sessionId = await repo.startSession(sessionUuid: 'racing-uuid');
    final session = await repo.watchSession(sessionId).first;

    final push = service.pushActiveSessionToWatch(session);
    final finish = repo
        .endSession(sessionId)
        .then((_) => service.notifySessionEnded('racing-uuid'));
    await Future.wait([push, finish]);
    await pumpEventQueue();

    // Whether the push made it out first depends on timing; that nothing
    // follows the end does not.
    expect(sessionCalls().last, 'endWorkoutOnWatch');
  });

  test('the end tells the watch whether the workout was saved or '
      'discarded', () async {
    final service = buildService();
    List<Object?> outcomes() => [
      for (final call in dispatchedCalls)
        if (call.method == 'endWorkoutOnWatch')
          (call.arguments as Map)['outcome'],
    ];

    final savedId = await repo.startSession(sessionUuid: 'saved-uuid');
    await repo.endSession(savedId);
    await service.notifySessionEnded('saved-uuid');

    final discardedId = await repo.startSession(sessionUuid: 'discarded-uuid');
    await service.pushActiveSessionToWatch(
      await repo.watchSession(discardedId).first,
    );
    await repo.deleteSession(discardedId);
    await service.notifySessionEnded('discarded-uuid');
    await pumpEventQueue();

    expect(outcomes(), ['saved', 'discarded']);
  });

  test('a finish from the watch is echoed back once, and the watch answering '
      'it is not echoed again', () async {
    buildService();
    await repo.startSession(sessionUuid: 'watch-finished');

    await emitWorkoutEnded('watch-finished');
    await pumpEventQueue(times: 40);
    await emitWorkoutEnded('watch-finished');
    await pumpEventQueue(times: 40);

    expect(sessionCalls(), ['endWorkoutOnWatch']);
  });

  test(
    'notifySessionEnded with explicit entityId dispatches cleanly even without previous push',
    () async {
      final service = buildService();

      await service.notifySessionEnded('explicit-uuid-99');
      await pumpEventQueue();

      final endCalls = dispatchedCalls
          .where((c) => c.method == 'endWorkoutOnWatch')
          .toList();
      expect(endCalls, hasLength(1));
      expect(endCalls.first.arguments, {'entity_id': 'explicit-uuid-99'});
    },
  );

  test(
    'myo_reps sets with miniSets sync properly and preserve meta in database',
    () async {
      buildService();
      final exerciseId = await createExercise('Bicep Curl');

      final payload = workoutEnvelopeJson(
        entityId: 'session-myo-1',
        revision: 1,
        exercises: [
          {
            'template': {'catalogExerciseId': exerciseId, 'name': 'Bicep Curl'},
            'sets': [
              {
                'weight': 30.0,
                'reps': 12,
                'completed': true,
                'setType': 'myo_reps',
                'setTypeMetaJson': '{"miniSets":[3,3,3]}',
              },
            ],
          },
        ],
      );
      await emitWorkoutUpdated(payload);
      await pumpEventQueue();

      final session = await repo.watchActiveSession().first;
      expect(session, isNotNull);

      final exercises = await repo.watchSessionExercises(session!.id).first;
      expect(exercises, hasLength(1));

      final sets = await repo
          .watchSetsForWorkoutExercise(exercises.first.id)
          .first;
      expect(sets, hasLength(1));
      expect(sets.first.setType, 'myo_reps');
      expect(sets.first.setTypeMetaJson, '{"miniSets":[3,3,3]}');
      expect(sets.first.weightKg, 30.0);
      expect(sets.first.reps, 12);
    },
  );

  test(
    'pushActiveSessionToWatch populates target weights, reps and performanceHint for uncompleted sets',
    () async {
      await container
          .read(sharedPreferencesProvider)
          .setString('performance_hint_mode', 'last');
      final service = buildService();
      final exerciseId = await createExercise('Bench Press');

      // 1. Create a prior completed session with 50kg x 12 reps
      final priorSessionId = await repo.startSession(
        sessionUuid: 'prior-uuid-1',
      );
      final priorExerciseId = await repo.addExerciseToSession(
        sessionId: priorSessionId,
        exerciseId: exerciseId,
      );
      final priorSetId = await repo.addSet(
        workoutExerciseId: priorExerciseId,
        reps: 12,
        weightKg: 50.0,
      );
      await repo.updateSet(
        setId: priorSetId,
        weightKg: 50.0,
        reps: 12,
        isCompleted: true,
      );
      await repo.endSession(priorSessionId);

      // 2. Start a new active session with 0kg / 0 reps
      final activeSessionId = await repo.startSession(
        sessionUuid: 'today-uuid-1',
      );
      final activeExerciseId = await repo.addExerciseToSession(
        sessionId: activeSessionId,
        exerciseId: exerciseId,
      );
      await repo.addSet(
        workoutExerciseId: activeExerciseId,
        reps: 0,
        weightKg: 0.0,
      );

      final activeSession = (await repo.watchActiveSession().first)!;
      await service.pushActiveSessionToWatch(activeSession);
      await pumpEventQueue();

      final syncCalls = dispatchedCalls
          .where((c) => c.method == 'syncActiveSession')
          .toList();
      expect(syncCalls, isNotEmpty);

      final callArgs = syncCalls.last.arguments as Map<dynamic, dynamic>;
      final envelope = WearSyncEnvelope.decode(
        callArgs['session_json'] as String,
        fallbackEntity: wearSyncEntityActiveWorkout,
        fallbackEntityId: 'today-uuid-1',
        fallbackOrigin: wearSyncOriginPhone,
      );
      final payload = envelope.payload;
      final exList = payload['exercises'] as List<dynamic>;
      expect(exList, hasLength(1));

      final ex = exList.first as Map<String, dynamic>;
      final template = ex['template'] as Map<String, dynamic>;
      expect(template['prevWeight'], 50.0);
      expect(template['prevReps'], 12);
      expect(template['performanceHint'], contains('50 kg × 12'));

      final plannedSets = template['plannedSets'] as List<dynamic>;
      expect(plannedSets, hasLength(2));
      expect(plannedSets.first['targetWeightKg'], 50.0);
      expect(plannedSets.first['targetReps'], 12);
      expect(plannedSets.last['targetWeightKg'], 50.0);
      expect(plannedSets.last['targetReps'], 12);

      final sets = ex['sets'] as List<dynamic>;
      expect(sets, hasLength(2));
      expect(sets.first['weight'], 0.0);
      expect(sets.first['reps'], 0);
      expect(sets.last['weight'], 0.0);
      expect(sets.last['reps'], 0);
    },
  );

  test('a delayed watch snapshot cannot overwrite newer phone reps or weight, '
      'but its newer completion still applies', () async {
    final service = buildService();
    final exerciseId = await createExercise('Bench Press');
    final sessionId = await repo.startSession(sessionUuid: 'field-sync-1');
    final workoutExerciseId = await repo.addExerciseToSession(
      sessionId: sessionId,
      exerciseId: exerciseId,
    );
    final set =
        (await repo.watchSetsForWorkoutExercise(workoutExerciseId).first)
            .single;
    await repo.updateSet(setId: set.id, weightKg: 80, reps: 8);

    final session = (await repo.watchActiveSession().first)!;
    await service.pushActiveSessionToWatch(session);
    await pumpEventQueue();

    Map<String, dynamic> latestSetFromPhone() {
      final call = dispatchedCalls.lastWhere(
        (candidate) => candidate.method == 'syncActiveSession',
      );
      final args = call.arguments as Map<dynamic, dynamic>;
      final envelope = WearSyncEnvelope.decode(
        args['session_json'] as String,
        fallbackEntity: wearSyncEntityActiveWorkout,
        fallbackEntityId: 'field-sync-1',
        fallbackOrigin: wearSyncOriginPhone,
      );
      final exercise =
          (envelope.payload['exercises'] as List<dynamic>).single
              as Map<String, dynamic>;
      return (exercise['sets'] as List<dynamic>).single as Map<String, dynamic>;
    }

    final staleSet = latestSetFromPhone();
    final staleVersions = Map<String, dynamic>.from(
      staleSet['syncVersions'] as Map,
    );

    // The user changes the set on the phone. This emits fresh per-field
    // stamps before the watch's older full snapshot arrives.
    await repo.updateSet(setId: set.id, weightKg: 85, reps: 10);
    await service.pushActiveSessionToWatch(session);
    await pumpEventQueue();
    final freshSet = latestSetFromPhone();
    final freshVersions = Map<String, dynamic>.from(
      freshSet['syncVersions'] as Map,
    );

    final completionVersion = <String, dynamic>{
      'revision': 999999999999999,
      'origin': wearSyncOriginWatch,
    };
    final delayedWatchUpdate = workoutEnvelopeJson(
      entityId: 'field-sync-1',
      revision: 999999999999999,
      updatedAtEpochMs: 999999999999999,
      exercises: [
        exerciseWithWireId(
          exerciseId,
          'Bench Press',
          wireId: 'exercise_$workoutExerciseId',
          sets: [
            {
              'wireId': 'set_${set.id}',
              'weight': 80,
              'reps': 8,
              'completed': true,
              'syncVersions': {
                // This is an old snapshot for editable values.
                'weight': staleVersions['weight'],
                'reps': staleVersions['reps'],
                // Completing the set is a distinct, newer action.
                'completion': completionVersion,
              },
            },
          ],
        ),
      ],
    );

    // Guard the fixture: phone edit really did mint a newer reps stamp.
    final staleRepsRevision = (staleVersions['reps'] as Map)['revision'] as int;
    final freshRepsRevision = (freshVersions['reps'] as Map)['revision'] as int;
    expect(freshRepsRevision, greaterThan(staleRepsRevision));

    await emitWorkoutUpdated(delayedWatchUpdate);
    await pumpEventQueue();

    final resolved =
        (await repo.watchSetsForWorkoutExercise(workoutExerciseId).first)
            .single;
    expect(resolved.weightKg, 85);
    expect(resolved.reps, 10);
    expect(resolved.isCompleted, isTrue);
  });

  test('active-session sync preserves the immutable program target', () async {
    final service = buildService();
    final exerciseId = await createExercise('Low-Bar Squat');
    final sessionId = await repo.startSession(sessionUuid: 'planned-uuid-1');
    final workoutExerciseId = await repo.addExerciseToSession(
      sessionId: sessionId,
      exerciseId: exerciseId,
    );

    await (db.update(
      db.workoutExercises,
    )..where((row) => row.id.equals(workoutExerciseId))).write(
      const WorkoutExercisesCompanion(
        plannedSlotRole: Value('main'),
        plannedTrainingMethod: Value('max_effort'),
        plannedPrescriptionWhy: Value('Max Effort squat wave.'),
        plannedWaveIndex: Value(1),
        plannedWaveCount: Value(4),
      ),
    );
    await (db.update(
      db.setEntries,
    )..where((row) => row.workoutExerciseId.equals(workoutExerciseId))).write(
      const SetEntriesCompanion(
        plannedRepsMin: Value(1),
        plannedRepsMax: Value(3),
        plannedWeightKg: Value(140),
        plannedRpeX10: Value(90),
        plannedRir: Value(1),
        plannedPercentOf1Rm: Value(92.5),
        plannedIntent: Value('top_set'),
      ),
    );

    final activeSession = (await repo.watchActiveSession().first)!;
    await service.pushActiveSessionToWatch(activeSession);
    await pumpEventQueue();

    final call = dispatchedCalls.lastWhere(
      (candidate) => candidate.method == 'syncActiveSession',
    );
    final args = call.arguments as Map<dynamic, dynamic>;
    final envelope = WearSyncEnvelope.decode(
      args['session_json'] as String,
      fallbackEntity: wearSyncEntityActiveWorkout,
      fallbackEntityId: 'planned-uuid-1',
      fallbackOrigin: wearSyncOriginPhone,
    );
    final exercise =
        (envelope.payload['exercises'] as List<dynamic>).single
            as Map<String, dynamic>;
    final template = exercise['template'] as Map<String, dynamic>;
    final planned =
        (template['plannedSets'] as List<dynamic>).single
            as Map<String, dynamic>;

    expect(template['trainingMethod'], 'max_effort');
    expect(template['waveLabel'], 'Wave 2/4');
    expect(template['prescriptionReason'], 'Max Effort squat wave.');
    expect(planned['targetRepsMin'], 1);
    expect(planned['targetRepsMax'], 3);
    expect(planned['targetWeightKg'], 140.0);
    expect(planned['targetRpe'], 9.0);
    expect(planned['targetRir'], 1);
    expect(planned['targetPercentOf1Rm'], 92.5);
    expect(planned['plannedIntent'], 'top_set');
  });

  test(
    'scheduleOutboundSync triggers push to watch immediately when not suppressed',
    () async {
      final service = buildService();
      final exerciseId = await createExercise('Squat');
      final sessionId = await repo.startSession(sessionUuid: 'leg-uuid-1');
      await repo.addExerciseToSession(
        sessionId: sessionId,
        exerciseId: exerciseId,
      );
      final session = (await repo.watchActiveSession().first)!;

      service.scheduleOutboundSync(session);
      await pumpEventQueue();

      final syncCalls = dispatchedCalls
          .where((c) => c.method == 'syncActiveSession')
          .toList();
      expect(syncCalls, isNotEmpty);
    },
  );

  test(
    'incoming watch set update applies cleanly when set sync state is unseeded without being trumped by a new phone stamp',
    () async {
      buildService();
      final exerciseId = await createExercise('Overhead Press');
      final sessionId = await repo.startSession(
        sessionUuid: 'unseeded-session-1',
      );
      final workoutExerciseId = await repo.addExerciseToSession(
        sessionId: sessionId,
        exerciseId: exerciseId,
      );
      final set =
          (await repo.watchSetsForWorkoutExercise(workoutExerciseId).first)
              .single;
      // Phone initialized set with 50kg, 10 reps, but never pushed to watch,
      // so _setSyncStates is empty for this set.
      await repo.updateSet(setId: set.id, weightKg: 50, reps: 10);

      // Watch sends update with weight 60, reps 12 with a moderate watch revision.
      final watchUpdate = workoutEnvelopeJson(
        entityId: 'unseeded-session-1',
        revision: 100,
        updatedAtEpochMs: 100,
        exercises: [
          exerciseWithWireId(
            exerciseId,
            'Overhead Press',
            wireId: 'exercise_$workoutExerciseId',
            sets: [
              {
                'wireId': 'set_${set.id}',
                'weight': 60,
                'reps': 12,
                'completed': false,
                'syncVersions': {
                  'weight': {'revision': 100, 'origin': wearSyncOriginWatch},
                  'reps': {'revision': 100, 'origin': wearSyncOriginWatch},
                  'completion': {
                    'revision': 100,
                    'origin': wearSyncOriginWatch,
                  },
                },
              },
            ],
          ),
        ],
      );

      await emitWorkoutUpdated(watchUpdate);
      await pumpEventQueue();

      final resolved =
          (await repo.watchSetsForWorkoutExercise(workoutExerciseId).first)
              .single;
      expect(resolved.weightKg, 60);
      expect(resolved.reps, 12);
    },
  );

  test(
    'scheduleOutboundSync drops echo notification when inside the suppression window',
    () async {
      final service = buildService();
      final exerciseId = await createExercise('Deadlift');
      final sessionId = await repo.startSession(
        sessionUuid: 'echo-guard-uuid-1',
      );
      final workoutExerciseId = await repo.addExerciseToSession(
        sessionId: sessionId,
        exerciseId: exerciseId,
      );
      final set =
          (await repo.watchSetsForWorkoutExercise(workoutExerciseId).first)
              .single;

      // Simulate receiving an update from watch. This applies to Drift and sets _suppressOutboundUntil.
      final watchUpdate = workoutEnvelopeJson(
        entityId: 'echo-guard-uuid-1',
        revision: 50,
        updatedAtEpochMs: 50,
        exercises: [
          exerciseWithWireId(
            exerciseId,
            'Deadlift',
            wireId: 'exercise_$workoutExerciseId',
            sets: [
              {
                'wireId': 'set_${set.id}',
                'weight': 100,
                'reps': 5,
                'completed': false,
                'syncVersions': {
                  'weight': {'revision': 50, 'origin': wearSyncOriginWatch},
                  'reps': {'revision': 50, 'origin': wearSyncOriginWatch},
                  'completion': {'revision': 50, 'origin': wearSyncOriginWatch},
                },
              },
            ],
          ),
        ],
      );

      await emitWorkoutUpdated(watchUpdate);
      await pumpEventQueue();

      dispatchedCalls.clear();

      final session = (await repo.watchActiveSession().first)!;
      // Drift stream emissions within the 500ms window call scheduleOutboundSync
      service.scheduleOutboundSync(session);
      await pumpEventQueue();

      final syncCalls = dispatchedCalls
          .where((c) => c.method == 'syncActiveSession')
          .toList();
      // Must not dispatch an echo back to the watch!
      expect(syncCalls, isEmpty);
    },
  );
  test(
    'watch receives the same adaptive per-set load as phone while actual blanks stay blank',
    () async {
      final service = buildService();
      final exerciseId = await createExercise('Adaptive Test Press');
      final sessionId = await repo.startSession(
        sessionUuid: 'adaptive-target-1',
      );
      final weId = await repo.addExerciseToSession(
        sessionId: sessionId,
        exerciseId: exerciseId,
        equipmentVariant: 'barbell',
      );
      final first = (await repo.watchSetsForWorkoutExercise(weId).first).single;
      final secondId = await repo.addSet(
        workoutExerciseId: weId,
        reps: 0,
        weightKg: 0,
      );
      await (db.update(
        db.setEntries,
      )..where((t) => t.workoutExerciseId.equals(weId))).write(
        const SetEntriesCompanion(
          plannedWeightKg: Value(100),
          plannedRepsMin: Value(5),
          plannedRepsMax: Value(5),
          plannedRpeX10: Value(80),
        ),
      );
      await repo.updateSet(
        setId: first.id,
        weightKg: 100,
        reps: 4,
        rpeX10: 95,
        isCompleted: true,
      );
      final session = (await repo.watchActiveSession().first)!;
      await service.pushActiveSessionToWatch(session);
      final call = dispatchedCalls.lastWhere(
        (c) => c.method == 'syncActiveSession',
      );
      final args = call.arguments as Map<dynamic, dynamic>;
      final envelope = WearSyncEnvelope.decode(
        args['session_json'] as String,
        fallbackEntity: wearSyncEntityActiveWorkout,
        fallbackEntityId: 'adaptive-target-1',
        fallbackOrigin: wearSyncOriginPhone,
      );
      final ex = (envelope.payload['exercises'] as List).single as Map;
      final template = ex['template'] as Map;
      final planned = (template['plannedSets'] as List).last as Map;
      expect(planned['targetWeightKg'], 92.5);
      expect(planned['targetReps'], 5);
      expect(planned['targetRpe'], 8.0);
      expect(template['performanceHint'], contains('92.5 kg × 5'));
      final actual = (ex['sets'] as List).last as Map;
      expect(actual['wireId'], 'set_$secondId');
      expect(actual['weight'], 0.0);
      expect(actual['reps'], 0);
      expect(actual.containsKey('rpe'), false);
    },
  );
}
