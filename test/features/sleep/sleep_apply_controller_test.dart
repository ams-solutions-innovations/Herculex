// The Sleep page's Apply flow against a real database: the provider reads
// today's session, the controller previews, applies and undoes, and the
// program and its templates are never written.

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/dashboard/application/dashboard_providers.dart';
import 'package:herculex/features/programs/domain/slot_role.dart';
import 'package:herculex/features/sleep/application/sleep_apply_to_workout.dart';
import 'package:herculex/features/sleep/domain/sleep_weightlifting_impact.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
import '../../support/test_database.dart';

SleepWeightliftingImpact _impact(double factor) => SleepWeightliftingImpact(
  readinessLevel: LiftingReadinessLevel.cautious,
  volumeFactor: factor,
  strengthCapacityPercent: 95,
  maxRecommendedRpe: 8,
  statusBadge: 'LIGHTER TODAY',
  headline: 'Good sleep, but short: fewer sets today',
  alertnessExplanation: '',
  muscleRepairExplanation: '',
  tacticalTips: const [],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  late AppDatabase db;
  late ProviderContainer container;

  setUp(() async {
    db = await openTestDatabase();
    final squat = await db
        .into(db.exerciseCatalog)
        .insert(
          ExerciseCatalogCompanion.insert(
            name: 'Apply Test Squat',
            primaryMuscle: 'Quads',
            equipment: 'Barbell',
            mechanics: 'compound',
            force: 'push',
            plane: 'axial',
          ),
        );
    final extension = await db
        .into(db.exerciseCatalog)
        .insert(
          ExerciseCatalogCompanion.insert(
            name: 'Apply Test Extension',
            primaryMuscle: 'Quads',
            equipment: 'Machine',
            mechanics: 'isolation',
            force: 'push',
            plane: 'sagittal',
          ),
        );
    final programId = await db
        .into(db.programs)
        .insert(ProgramsCompanion.insert(name: 'Apply test'));
    final weekId = await db
        .into(db.programWeeks)
        .insert(
          ProgramWeeksCompanion.insert(programId: programId, weekIndex: 0),
        );
    final dayId = await db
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
          exerciseId: squat,
          orderIndex: 0,
          slotRole: Value(SlotRole.main.id),
          targetSets: const Value(4),
        ),
        ProgramDayExercisesCompanion.insert(
          programDayId: dayId,
          exerciseId: extension,
          orderIndex: 1,
          slotRole: Value(SlotRole.isolation.id),
          targetSets: const Value(4),
        ),
      ]);
    });
    await db
        .into(db.scheduledWorkouts)
        .insert(
          ScheduledWorkoutsCompanion.insert(
            programId: Value(programId),
            programDayId: Value(dayId),
            dateIso: '2026-12-19',
            orderIndex: const Value(0),
          ),
        );
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(FakeClock(DateTime(2026, 12, 19, 7))),
      ],
    );
    // The shared stream keeps today's session fresh while the page is open.
    final keepAlive = container.listen(
      todaysScheduledWorkoutProvider,
      (_, _) {},
    );
    addTearDown(keepAlive.close);
  });
  tearDown(() async {
    container.dispose();
    await db.close();
  });

  Future<List<Object?>> programSnapshot() async => [
    (await db.select(db.programDayExercises).get())
        .map((e) => e.toJson())
        .toList(),
    (await db.select(db.programDays).get()).map((e) => e.toJson()).toList(),
    (await db.select(db.workoutTemplates).get()).length,
    (await db.select(db.templateSets).get()).length,
  ];

  test("reads today's session", () async {
    final state = await container.read(sleepWorkoutAdjustmentProvider.future);

    expect(state, isNotNull);
    expect(state!.sessionName, isNotEmpty);
    expect(state.canAdjust, isTrue);
    expect(state.isApplied, isFalse);
    expect(state.workingSets, greaterThan(0));
  });

  test('previews, applies and undoes, leaving the program alone', () async {
    final controller = container.read(sleepApplyControllerProvider);
    final programBefore = await programSnapshot();
    final original = (await container.read(
      sleepWorkoutAdjustmentProvider.future,
    ))!;

    final preview = await controller.preview(_impact(0.85), original);
    expect(preview, isNotNull);
    expect(preview!.before, original.workingSets);
    expect(preview.after, lessThan(preview.before));
    expect(preview.changes.map((c) => c.name), contains('Apply Test Squat'));
    // A preview writes nothing.
    expect(await db.select(db.adaptationOverrides).get(), isEmpty);

    await controller.apply(preview);
    final applied = (await container.read(
      sleepWorkoutAdjustmentProvider.future,
    ))!;
    expect(applied.isApplied, isTrue);
    expect(applied.workingSets, preview.after);
    expect(await programSnapshot(), programBefore);

    await controller.undo(applied.appliedProposalId!);
    final restored = (await container.read(
      sleepWorkoutAdjustmentProvider.future,
    ))!;
    expect(restored.isApplied, isFalse);
    expect(restored.workingSets, original.workingSets);
    expect(await programSnapshot(), programBefore);
  });

  test('offers nothing for a night that asks for no lighter session', () async {
    final controller = container.read(sleepApplyControllerProvider);
    final state = (await container.read(
      sleepWorkoutAdjustmentProvider.future,
    ))!;

    expect(await controller.preview(_impact(1.0), state), isNull);
    expect(await controller.preview(_impact(1.05), state), isNull);
    expect(await db.select(db.adaptationProposals).get(), isEmpty);
  });

  test('does not offer a second time once it is applied', () async {
    final controller = container.read(sleepApplyControllerProvider);
    final state = (await container.read(
      sleepWorkoutAdjustmentProvider.future,
    ))!;
    await controller.apply((await controller.preview(_impact(0.85), state))!);

    final applied = (await container.read(
      sleepWorkoutAdjustmentProvider.future,
    ))!;
    expect(await controller.preview(_impact(0.85), applied), isNull);
  });

  test('offers again after an undo', () async {
    final controller = container.read(sleepApplyControllerProvider);
    final state = (await container.read(
      sleepWorkoutAdjustmentProvider.future,
    ))!;
    await controller.apply((await controller.preview(_impact(0.85), state))!);
    final applied = (await container.read(
      sleepWorkoutAdjustmentProvider.future,
    ))!;
    await controller.undo(applied.appliedProposalId!);
    final restored = (await container.read(
      sleepWorkoutAdjustmentProvider.future,
    ))!;

    expect(await controller.preview(_impact(0.85), restored), isNotNull);
  });
}
