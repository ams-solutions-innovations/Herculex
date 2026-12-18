// Applying a recovery adjustment from the Sleep page: it changes one scheduled
// session only, shows what it will change, and can be taken back.

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/programs/data/programs_repository.dart';
import 'package:herculex/features/programs/data/weekly_adaptation_repository.dart';
import 'package:herculex/features/programs/domain/slot_role.dart';
import 'package:herculex/features/workouts/data/planned_session_resolver.dart';
import 'package:herculex/features/workouts/data/scheduled_workout_service.dart';
import 'package:herculex/features/workouts/data/templates_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/test_database.dart';

class _FixedClock implements Clock {
  const _FixedClock(this.time);
  final DateTime time;
  @override
  DateTime now() => time;
}

final _now = DateTime(2026, 12, 19, 8);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  late AppDatabase db;
  late WeeklyAdaptationRepository repository;
  late int scheduleId;
  late int dayId;
  late int squatId;
  late int extensionId;

  setUp(() async {
    db = await openTestDatabase();
    repository = WeeklyAdaptationRepository(db, _FixedClock(_now));
    squatId = await db
        .into(db.exerciseCatalog)
        .insert(
          ExerciseCatalogCompanion.insert(
            name: 'Sleep Test Squat',
            primaryMuscle: 'Quads',
            equipment: 'Barbell',
            mechanics: 'compound',
            force: 'push',
            plane: 'axial',
          ),
        );
    extensionId = await db
        .into(db.exerciseCatalog)
        .insert(
          ExerciseCatalogCompanion.insert(
            name: 'Sleep Test Extension',
            primaryMuscle: 'Quads',
            equipment: 'Machine',
            mechanics: 'isolation',
            force: 'push',
            plane: 'sagittal',
          ),
        );
    final programId = await db
        .into(db.programs)
        .insert(ProgramsCompanion.insert(name: 'Sleep apply test'));
    final weekId = await db
        .into(db.programWeeks)
        .insert(
          ProgramWeeksCompanion.insert(programId: programId, weekIndex: 0),
        );
    dayId = await db
        .into(db.programDays)
        .insert(
          ProgramDaysCompanion.insert(
            programWeekId: weekId,
            dayOfWeek: 6,
            name: 'Lower',
          ),
        );
    await db.batch((batch) {
      batch.insertAll(db.programDayExercises, [
        ProgramDayExercisesCompanion.insert(
          programDayId: dayId,
          exerciseId: squatId,
          orderIndex: 0,
          slotRole: Value(SlotRole.main.id),
          targetSets: const Value(4),
        ),
        ProgramDayExercisesCompanion.insert(
          programDayId: dayId,
          exerciseId: extensionId,
          orderIndex: 1,
          slotRole: Value(SlotRole.isolation.id),
          targetSets: const Value(4),
        ),
      ]);
    });
    scheduleId = await db
        .into(db.scheduledWorkouts)
        .insert(
          ScheduledWorkoutsCompanion.insert(
            programId: Value(programId),
            programDayId: Value(dayId),
            dateIso: '2026-12-19',
            orderIndex: const Value(0),
          ),
        );
  });
  tearDown(() => db.close());

  Future<int> workingSetsOfPlan() async {
    final schedule = await (db.select(
      db.scheduledWorkouts,
    )..where((s) => s.id.equals(scheduleId))).getSingle();
    final plan = await PlannedSessionResolver(
      db,
    ).resolveScheduledWorkout(schedule);
    return plan.exercises.fold<int>(
      0,
      (n, e) => n + e.sets.where((s) => !s.isWarmup).length,
    );
  }

  Future<StoredAdaptationProposal> propose() async {
    final proposal = await repository.proposeForLowRecovery(
      scheduleId,
      volumeFactor: 0.85,
      reason: 'A short night.',
    );
    expect(proposal, isNotNull);
    return proposal!;
  }

  /// Everything a template or program edit would touch.
  Future<List<Object?>> programSnapshot() async => [
    (await db.select(db.programDayExercises).get())
        .map((e) => e.toJson())
        .toList(),
    (await db.select(db.programDays).get()).map((e) => e.toJson()).toList(),
    (await db.select(db.programs).get()).map((e) => e.toJson()).toList(),
    (await db.select(db.workoutTemplates).get()).length,
    (await db.select(db.templateExercises).get()).length,
    (await db.select(db.templateSets).get()).length,
  ];

  group('what the session has now', () {
    test('counts working sets and says whether it can still change', () async {
      final state = await repository.recoveryAdjustmentState(scheduleId);

      expect(state, isNotNull);
      expect(state!.sessionName, isNotEmpty);
      expect(state.workingSets, await workingSetsOfPlan());
      expect(state.canAdjust, isTrue);
      expect(state.isApplied, isFalse);
    });

    test('a session with no program has nothing to adjust', () async {
      final oneOff = await db
          .into(db.scheduledWorkouts)
          .insert(ScheduledWorkoutsCompanion.insert(dateIso: '2026-12-19'));

      expect(await repository.recoveryAdjustmentState(oneOff), isNull);
      expect(await repository.recoveryAdjustmentState(9999), isNull);
    });
  });

  group('the before and after', () {
    test('names each exercise that loses sets', () async {
      final proposal = await propose();

      final changes = await repository.rowChanges(proposal);

      final squat = changes.firstWhere((c) => c.name == 'Sleep Test Squat');
      expect(squat.after, 2, reason: 'a compound lift is capped at two sets');
      expect(squat.before, greaterThan(2));
      final extension = changes.firstWhere(
        (c) => c.name == 'Sleep Test Extension',
      );
      expect(extension.after, lessThan(extension.before));
      expect(extension.after, greaterThan(0));
    });

    test('adds up to the session total', () async {
      final before = await workingSetsOfPlan();
      final proposal = await propose();
      final changes = await repository.rowChanges(proposal);

      final lost = changes.fold<int>(0, (n, c) => n + c.before - c.after);
      expect(
        proposal.proposal.changes.single.plan.workingSetCount,
        before - lost,
      );
    });

    test('writes nothing', () async {
      final proposal = await propose();
      await repository.rowChanges(proposal);

      expect(await db.select(db.adaptationOverrides).get(), isEmpty);
      expect(
        await workingSetsOfPlan(),
        (await repository.recoveryAdjustmentState(scheduleId))!.workingSets,
      );
    });
  });

  group('applying', () {
    test(
      'changes that session and leaves the program and templates alone',
      () async {
        final before = await workingSetsOfPlan();
        final programBefore = await programSnapshot();
        final proposal = await propose();

        await repository.accept(proposal.id);

        expect(await workingSetsOfPlan(), lessThan(before));
        final overrides = await db.select(db.adaptationOverrides).get();
        expect(overrides.map((o) => o.scheduleId), [scheduleId]);
        expect(await programSnapshot(), programBefore);
      },
    );

    test('shows as applied, with the new set count', () async {
      final proposal = await propose();
      await repository.accept(proposal.id);

      final state = await repository.recoveryAdjustmentState(scheduleId);
      expect(state!.isApplied, isTrue);
      expect(state.appliedProposalId, proposal.id);
      expect(state.workingSets, await workingSetsOfPlan());
    });

    test('is not offered a second time', () async {
      final proposal = await propose();
      await repository.accept(proposal.id);

      expect(
        await repository.proposeForLowRecovery(
          scheduleId,
          volumeFactor: 0.85,
          reason: 'A short night.',
        ),
        isNull,
      );
    });
  });

  group('undo', () {
    test('puts the original plan back', () async {
      final before = await workingSetsOfPlan();
      final proposal = await propose();
      await repository.accept(proposal.id);
      expect(await workingSetsOfPlan(), lessThan(before));

      await repository.undoRecoveryAdjustment(proposal.id);

      expect(await workingSetsOfPlan(), before);
      final state = await repository.recoveryAdjustmentState(scheduleId);
      expect(state!.isApplied, isFalse);
      expect(state.workingSets, before);
    });

    test('leaves the program and templates exactly as they were', () async {
      final programBefore = await programSnapshot();
      final proposal = await propose();
      await repository.accept(proposal.id);
      await repository.undoRecoveryAdjustment(proposal.id);

      expect(await programSnapshot(), programBefore);
    });

    test('keeps a record: the override is tombstoned, not deleted', () async {
      final proposal = await propose();
      await repository.accept(proposal.id);
      await repository.undoRecoveryAdjustment(proposal.id);

      final overrides = await db.select(db.adaptationOverrides).get();
      expect(overrides, hasLength(1));
      expect(overrides.single.deletedAt, isNotNull);
      final row = await (db.select(
        db.adaptationProposals,
      )..where((p) => p.id.equals(proposal.id))).getSingle();
      expect(row.decision, 'expired');
    });

    test('can be applied again afterwards', () async {
      final before = await workingSetsOfPlan();
      final first = await propose();
      await repository.accept(first.id);
      await repository.undoRecoveryAdjustment(first.id);

      final second = await propose();
      await repository.accept(second.id);

      expect(second.id, isNot(first.id));
      expect(await workingSetsOfPlan(), lessThan(before));
    });

    test('twice is harmless', () async {
      final before = await workingSetsOfPlan();
      final proposal = await propose();
      await repository.accept(proposal.id);

      await repository.undoRecoveryAdjustment(proposal.id);
      await repository.undoRecoveryAdjustment(proposal.id);

      expect(await workingSetsOfPlan(), before);
    });

    test('is refused once the workout has been started', () async {
      final proposal = await propose();
      await repository.accept(proposal.id);
      final service = ScheduledWorkoutService(
        db,
        _FixedClock(_now),
        ProgramsRepository(db),
        TemplatesRepository(db),
      );
      await service.startScheduledWorkoutById(scheduleId);

      await expectLater(
        repository.undoRecoveryAdjustment(proposal.id),
        throwsA(isA<AdaptationStaleException>()),
      );
      final state = await repository.recoveryAdjustmentState(scheduleId);
      expect(state!.canAdjust, isFalse);
      expect(
        (await db.select(db.adaptationOverrides).get()).single.deletedAt,
        isNull,
      );
    });
  });
}
