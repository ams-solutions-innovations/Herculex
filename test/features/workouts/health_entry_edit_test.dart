import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/health/application/health_providers.dart';
import 'package:herculex/features/health/data/health_grant_store.dart';
import 'package:herculex/features/health/data/health_service.dart';
import 'package:herculex/features/workout_import/data/workout_import_repository.dart';
import 'package:herculex/features/workout_import/domain/imported_workout.dart';
import 'package:herculex/features/workout_report/presentation/workout_report_card.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/features/workouts/data/workouts_repository.dart';
import 'package:herculex/features/workouts/presentation/views/active_workout_view.dart';
import 'package:herculex/features/workouts/presentation/views/workout_history_view.dart';
import 'package:herculex/features/workouts/presentation/widgets/health_summary_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
import '../../support/fake_health_adapter.dart';
import '../../support/test_database.dart';

final _start = DateTime(2026, 12, 7, 18);
final _end = DateTime(2026, 12, 7, 19, 5);

void main() {
  late AppDatabase db;
  late FakeClock clock;
  late FakeHealthAdapter health;

  setUp(() async {
    db = await openTestDatabase();
    clock = FakeClock(DateTime(2026, 12, 7, 21));
    health = FakeHealthAdapter();
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// One Apple Health summary: 18:00 to 19:05, 412 kcal, no sets.
  Future<int> healthEntry() async {
    await WorkoutImportRepository(
      db,
      WorkoutsRepository(db, clock),
    ).importWorkouts(ImportSource.appleHealth, [
      ImportedWorkout(
        externalId: 'mixed',
        title: 'Mixed cardio',
        startedAt: _start,
        endedAt: _end,
        caloriesKcal: 412,
        exercises: const [],
      ),
    ]);
    return (await db.select(db.workoutSessions).getSingle()).id;
  }

  Future<WorkoutSessionData> session() =>
      db.select(db.workoutSessions).getSingle();

  Future<int> anExercise() => db
      .into(db.exerciseCatalog)
      .insert(
        ExerciseCatalogCompanion.insert(
          name: 'Rowing Test Exercise',
          primaryMuscle: 'Back',
          equipment: 'Machine',
          mechanics: 'compound',
          force: 'pull',
          plane: 'horizontal',
        ),
      );

  Future<void> run(
    WidgetTester tester,
    int sessionId,
    Future<void> Function(ProviderContainer container) check,
  ) async {
    tester.view.physicalSize = const Size(2100, 4200);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'health_access_granted_v1': true});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        appDatabaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(clock),
        platformCapabilitiesProvider.overrideWithValue(
          const PlatformCapabilities(
            isWeb: false,
            platform: TargetPlatform.iOS,
          ),
        ),
        healthServiceProvider.overrideWithValue(
          HealthService(
            db,
            clock,
            health: health,
            grants: HealthGrantStore(prefs),
          ),
        ),
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(home: WorkoutHistoryView(sessionId: sessionId)),
      ),
    );
    try {
      await settle(tester);
      await check(container);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(() async => container.dispose());
      await settle(tester);
      await tester.pump(const Duration(seconds: 8));
      await tester.runAsync(db.close);
    }
  }

  testWidgets('the summary offers to paste the workout, unless it carries a '
      'photo', (tester) async {
    final id = await healthEntry();
    await run(tester, id, (_) async {
      expect(find.text('Paste from Hevy'), findsOneWidget);
      unawaited(
        (db.update(db.workoutSessions)..where((s) => s.id.equals(id))).write(
          const WorkoutSessionsCompanion(photoPath: Value('a.jpg')),
        ),
      );
      await settle(tester);
      expect(find.text('Paste from Hevy'), findsNothing);
    });
  });

  testWidgets('Add exercises opens the editor on that session', (tester) async {
    final id = await healthEntry();
    await run(tester, id, (_) async {
      expect(find.byType(HealthSummaryCard), findsOneWidget);
      expect(find.byType(WorkoutReportCard), findsNothing);
      await tester.tap(find.text('Add exercises'));
      await settle(tester);
      final editor = tester.widget<ActiveWorkoutView>(
        find.byType(ActiveWorkoutView),
      );
      expect(editor.isEditMode, isTrue);
      expect(editor.session.id, id);
    });
  });

  testWidgets('time and calories survive adding an exercise, the report '
      'appears and nothing is written to Apple Health', (tester) async {
    final id = await healthEntry();
    final before = await session();
    final exerciseId = await anExercise();
    await run(tester, id, (container) async {
      await tester.tap(find.text('Add exercises'));
      await settle(tester);
      // As the exercise picker does. Not inside runAsync: the screen's own
      // queries are waiting on the fake clock and would never be released.
      unawaited(
        container
            .read(workoutsRepositoryProvider)
            .addExerciseToSession(sessionId: id, exerciseId: exerciseId),
      );
      await settle(tester);
      await tester.tap(find.text('Done'));
      await settle(tester);

      final after = await session();
      expect(
        (after.startedAt, after.endedAt, after.caloriesBurned),
        (before.startedAt, before.endedAt, before.caloriesBurned),
      );
      expect(after.caloriesBurned, 412);
      expect(find.byType(HealthSummaryCard), findsNothing);
      expect(find.byType(WorkoutReportCard), findsOneWidget);
      expect(health.writes, isEmpty);
      // The sync button stays hidden: it would copy the workout there.
      expect(find.byTooltip('Sync with Health Connect'), findsNothing);
    });
  });
}
