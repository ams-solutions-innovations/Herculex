import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/notifications/in_app_notification_controller.dart';
import 'package:herculex/core/notifications/in_app_notification_model.dart';
import 'package:herculex/core/utils/units.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/analytics/application/analytics_providers.dart';
import 'package:herculex/features/gamification/application/gamification_providers.dart';
import 'package:herculex/features/workouts/application/workout_options_providers.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late ProviderContainer container;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    db = AppDatabase.forTesting(NativeDatabase.memory());
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        sharedPreferencesProvider.overrideWithValue(prefs),
        weightFormatProvider.overrideWithValue(
          const WeightFormat(MeasurementUnit.metric),
        ),
      ],
    );
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  Future<int> insertExercise(String name) {
    return db
        .into(db.exerciseCatalog)
        .insert(
          ExerciseCatalogCompanion.insert(
            name: name,
            primaryMuscle: 'Chest',
            equipment: 'Barbell',
            mechanics: 'compound',
            force: 'push',
            plane: 'horizontal',
          ),
        );
  }

  List<InAppNotificationItem> collectedItems() {
    final state = container.read(inAppNotificationControllerProvider);
    return [if (state.current != null) state.current!, ...state.queue];
  }

  test('PR alerts switched off: nothing is announced, so no moment', () async {
    container.read(livePrAlertProvider.notifier).set(false);
    final exId = await insertExercise('Bench Press');
    final repo = container.read(workoutsRepositoryProvider);

    Future<int> session(DateTime at, {bool ended = false}) => db
        .into(db.workoutSessions)
        .insert(
          WorkoutSessionsCompanion.insert(
            startedAt: at,
            endedAt: Value(ended ? at : null),
          ),
        );
    Future<int> set(int sessionId, double kg) async {
      final weId = await db
          .into(db.workoutExercises)
          .insert(
            WorkoutExercisesCompanion.insert(
              sessionId: sessionId,
              exerciseId: exId,
              orderIndex: 0,
            ),
          );
      final id = await db
          .into(db.setEntries)
          .insert(
            SetEntriesCompanion.insert(
              workoutExerciseId: weId,
              setIndex: 0,
              weightKg: kg,
              reps: 5,
            ),
          );
      await repo.updateSet(setId: id, isCompleted: true);
      return id;
    }

    await set(await session(DateTime(2026, 6, 1), ended: true), 100);
    final heavier = await set(await session(DateTime(2026, 6, 8)), 120);

    await container
        .read(gamificationServiceProvider)
        .onSetCompletedById(heavier);

    expect(collectedItems(), isEmpty);
  });

  test(
    'onSetCompletedById reads freshly updated set, triggers volume PR mid-session, and dedupes re-checks',
    () async {
      final exId = await insertExercise('Bench Press');

      // Past completed session: 1 set of 100kg x 6 (600kg tonnage, e1RM ~118kg)
      final pastSessionId = await db
          .into(db.workoutSessions)
          .insert(
            WorkoutSessionsCompanion.insert(
              startedAt: DateTime(2026, 6, 1, 9, 0),
              endedAt: Value(DateTime(2026, 6, 1, 9, 45)),
            ),
          );
      final pastWeId = await db
          .into(db.workoutExercises)
          .insert(
            WorkoutExercisesCompanion.insert(
              sessionId: pastSessionId,
              exerciseId: exId,
              orderIndex: 0,
            ),
          );
      await db
          .into(db.setEntries)
          .insert(
            SetEntriesCompanion.insert(
              workoutExerciseId: pastWeId,
              setIndex: 0,
              weightKg: 100,
              reps: 6,
              isCompleted: const Value(true),
            ),
          );

      // Prime trainingSnapshotProvider before current workout sets are logged
      // (simulating the real app where snapshot is cached during an active session).
      final sub = container.listen(trainingSnapshotProvider, (_, _) {});
      addTearDown(sub.close);
      await container.read(trainingSnapshotProvider.future);

      // Start active session
      final activeSessionId = await db
          .into(db.workoutSessions)
          .insert(
            WorkoutSessionsCompanion.insert(
              startedAt: DateTime(2026, 6, 8, 9, 0),
            ),
          );
      final activeWeId = await db
          .into(db.workoutExercises)
          .insert(
            WorkoutExercisesCompanion.insert(
              sessionId: activeSessionId,
              exerciseId: exId,
              orderIndex: 0,
            ),
          );

      // Insert Set 1 initially blank (0kg x 0), then update & complete via repo
      final set1Id = await db
          .into(db.setEntries)
          .insert(
            SetEntriesCompanion.insert(
              workoutExerciseId: activeWeId,
              setIndex: 0,
              weightKg: 0,
              reps: 0,
              isCompleted: const Value(false),
            ),
          );

      final repo = container.read(workoutsRepositoryProvider);
      await repo.updateSet(
        setId: set1Id,
        weightKg: 105,
        reps: 5,
        isCompleted: true,
      );

      final gamification = container.read(gamificationServiceProvider);
      await gamification.onSetCompletedById(set1Id);

      // Set 1 (105x5 = 525kg tonnage, e1RM ~120.5kg) beats 100x6 (e1RM ~118kg)
      expect(
        collectedItems().where((n) => n.type == AchievementType.weightPr),
        hasLength(1),
      );
      expect(
        collectedItems().where(
          (n) => n.type == AchievementType.exerciseTonnagePr,
        ),
        isEmpty,
      );

      // Uncheck and re-check Set 1 -> must NOT fire duplicate Weight PR
      container.read(inAppNotificationControllerProvider.notifier).clear();
      await repo.updateSet(setId: set1Id, isCompleted: false);
      await repo.updateSet(setId: set1Id, isCompleted: true);
      await gamification.onSetCompletedById(set1Id);
      expect(collectedItems(), isEmpty);

      // Set 2: 105kg x 5 again -> must NOT repeat Weight PR,
      // MUST fire Exercise Volume PR (525 + 525 = 1,050kg > 600kg + 20kg)!
      final set2Id = await db
          .into(db.setEntries)
          .insert(
            SetEntriesCompanion.insert(
              workoutExerciseId: activeWeId,
              setIndex: 1,
              weightKg: 105,
              reps: 5,
              isCompleted: const Value(true),
            ),
          );
      await gamification.onSetCompletedById(set2Id);

      final set2Items = collectedItems();
      expect(
        set2Items.where((n) => n.type == AchievementType.weightPr),
        isEmpty,
      );
      expect(
        set2Items.where((n) => n.type == AchievementType.exerciseTonnagePr),
        hasLength(1),
      );
    },
  );

  group('Live PR alert setting', () {
    /// A past 100 x 6, then a freshly checked 105 x 5 that beats it.
    Future<int> checkedPrSet() async {
      final exId = await insertExercise('Bench Press');
      final past = await db
          .into(db.workoutSessions)
          .insert(
            WorkoutSessionsCompanion.insert(
              startedAt: DateTime(2026, 6, 1, 9),
              endedAt: Value(DateTime(2026, 6, 1, 9, 45)),
            ),
          );
      final pastWe = await db
          .into(db.workoutExercises)
          .insert(
            WorkoutExercisesCompanion.insert(
              sessionId: past,
              exerciseId: exId,
              orderIndex: 0,
            ),
          );
      await db
          .into(db.setEntries)
          .insert(
            SetEntriesCompanion.insert(
              workoutExerciseId: pastWe,
              setIndex: 0,
              weightKg: 100,
              reps: 6,
              isCompleted: const Value(true),
            ),
          );
      final sub = container.listen(trainingSnapshotProvider, (_, _) {});
      addTearDown(sub.close);
      await container.read(trainingSnapshotProvider.future);
      final active = await db
          .into(db.workoutSessions)
          .insert(
            WorkoutSessionsCompanion.insert(startedAt: DateTime(2026, 6, 8, 9)),
          );
      final activeWe = await db
          .into(db.workoutExercises)
          .insert(
            WorkoutExercisesCompanion.insert(
              sessionId: active,
              exerciseId: exId,
              orderIndex: 0,
            ),
          );
      return db
          .into(db.setEntries)
          .insert(
            SetEntriesCompanion.insert(
              workoutExerciseId: activeWe,
              setIndex: 0,
              weightKg: 105,
              reps: 5,
              isCompleted: const Value(true),
            ),
          );
    }

    test('is on by default, so a PR set is announced', () async {
      final setId = await checkedPrSet();

      await container
          .read(gamificationServiceProvider)
          .onSetCompletedById(setId);

      expect(
        collectedItems().where((n) => n.type == AchievementType.weightPr),
        hasLength(1),
      );
    });

    test('switched off, the same PR set is not announced', () async {
      await container.read(livePrAlertProvider.notifier).set(false);
      final setId = await checkedPrSet();

      await container
          .read(gamificationServiceProvider)
          .onSetCompletedById(setId);

      expect(collectedItems(), isEmpty);
    });

    test('switched back on, the next PR is announced again', () async {
      await container.read(livePrAlertProvider.notifier).set(false);
      final setId = await checkedPrSet();
      final service = container.read(gamificationServiceProvider);
      await service.onSetCompletedById(setId);
      expect(collectedItems(), isEmpty);

      await container.read(livePrAlertProvider.notifier).set(true);
      await service.onSetCompletedById(setId);

      expect(
        collectedItems().where((n) => n.type == AchievementType.weightPr),
        hasLength(1),
      );
    });
  });
}
