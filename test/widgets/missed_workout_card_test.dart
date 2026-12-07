import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health/health.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/dashboard/presentation/dashboard_view.dart';
import 'package:herculex/features/health/application/health_providers.dart';
import 'package:herculex/features/health/data/health_grant_store.dart';
import 'package:herculex/features/health/data/health_service.dart';
import 'package:herculex/features/workout_import/application/workout_import_providers.dart';
import 'package:herculex/features/workout_import/data/handled_health_workouts_store.dart';
import 'package:herculex/features/workout_import/data/workout_import_repository.dart';
import 'package:herculex/features/workout_import/presentation/missed_workout_card.dart';
import 'package:herculex/features/workouts/data/workouts_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_clock.dart';
import '../support/fake_health_adapter.dart';
import '../support/test_database.dart';

final _now = DateTime(2026, 12, 7, 12);
const _title = 'Workout found in Apple Health';

void main() {
  late AppDatabase db;
  late FakeHealthAdapter health;
  late SharedPreferences prefs;

  setUp(() async {
    db = await openTestDatabase();
    health = FakeHealthAdapter([
      workoutPoint(
        'lift',
        start: DateTime(2026, 12, 3, 18),
        activity: HealthWorkoutActivityType.TRADITIONAL_STRENGTH_TRAINING,
      ),
      workoutPoint('run', start: DateTime(2026, 12, 6, 7)),
    ]);
  });

  tearDown(() => db.close());

  Future<void> run(
    WidgetTester tester,
    Future<void> Function() check, {
    bool granted = true,
  }) async {
    SharedPreferences.setMockInitialValues({
      if (granted) 'health_access_granted_v1': true,
    });
    prefs = await SharedPreferences.getInstance();
    final clock = FakeClock(_now);
    await tester.pumpWidget(
      ProviderScope(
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
          workoutImportRepositoryProvider.overrideWithValue(
            WorkoutImportRepository(db, WorkoutsRepository(db, clock)),
          ),
        ],
        child: const MaterialApp(home: Scaffold(body: MissedWorkoutCard())),
      ),
    );
    try {
      await tester.pumpAndSettle();
      await check();
    } finally {
      // Drift streams must be gone before the database closes.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle(const Duration(seconds: 8));
    }
  }

  Future<List<WorkoutSessionData>> sessions() =>
      db.select(db.workoutSessions).get();

  testWidgets('offers the newest missed workout and adds it in one tap', (
    tester,
  ) async {
    await run(tester, () async {
      expect(find.text(_title), findsOneWidget);
      expect(find.text('Running'), findsOneWidget);
      expect(find.text('Strength training'), findsNothing);
      expect(find.textContaining('40 min · 410 kcal'), findsOneWidget);
      expect(await sessions(), isEmpty);
      expect(health.lastReadFrom, DateTime(2026, 11, 30, 12), reason: '7 days');

      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();

      expect((await sessions()).map((s) => s.name), ['Running']);
      expect(find.text('Strength training'), findsOneWidget);
      expect(HandledHealthWorkoutsStore(prefs).ids(), {'run'});
    });
  });

  testWidgets('a closed one is not offered again', (tester) async {
    await run(tester, () async {
      await tester.tap(find.byTooltip('Dismiss'));
      await tester.pumpAndSettle();
      expect(find.text('Strength training'), findsOneWidget);

      await tester.tap(find.byTooltip('Dismiss'));
      await tester.pumpAndSettle();
      expect(find.text(_title), findsNothing);
      expect(await sessions(), isEmpty);
      expect(HandledHealthWorkoutsStore(prefs).ids(), {'run', 'lift'});
    });
  });

  testWidgets('without a grant of its own it reads and asks nothing', (
    tester,
  ) async {
    await run(tester, granted: false, () async {
      expect(find.text(_title), findsNothing);
      expect(health.lastReadFrom, isNull);
      expect(health.authorizationRequests, 0);
    });
  });

  testWidgets('walks, short ones and logged ones are left alone', (
    tester,
  ) async {
    health.workouts = [
      workoutPoint(
        'walk',
        start: DateTime(2026, 12, 5, 7),
        activity: HealthWorkoutActivityType.WALKING,
      ),
      workoutPoint(
        'short',
        start: DateTime(2026, 12, 6, 7),
        length: const Duration(minutes: 6),
      ),
      workoutPoint('logged', start: DateTime(2026, 12, 4, 18)),
    ];
    await db
        .into(db.workoutSessions)
        .insert(
          WorkoutSessionsCompanion.insert(
            startedAt: DateTime(2026, 12, 4, 18),
            endedAt: Value(DateTime(2026, 12, 4, 19)),
          ),
        );

    await run(tester, () async {
      expect(find.text(_title), findsNothing);
    });
  });

  testWidgets('goes away when the workout turns up in Herculex', (
    tester,
  ) async {
    await run(tester, () async {
      for (final day in [3, 6]) {
        await db
            .into(db.workoutSessions)
            .insert(
              WorkoutSessionsCompanion.insert(
                startedAt: DateTime(2026, 12, day, day == 3 ? 18 : 7),
                endedAt: Value(DateTime(2026, 12, day, day == 3 ? 19 : 8)),
              ),
            );
      }
      await tester.pumpAndSettle();

      expect(find.text(_title), findsNothing);
    });
  });

  testWidgets('Home carries the card', (tester) async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    // A phone layout the wide test font does not overflow.
    addTearDown(tester.view.reset);
    tester.view.physicalSize =
        const Size(700, 600) * tester.view.devicePixelRatio;
    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        appDatabaseProvider.overrideWithValue(db),
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: DashboardView()),
      ),
    );
    try {
      await settle();
      expect(find.byType(MissedWorkoutCard), findsOneWidget);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(() async => container.dispose());
      // Let queries already in flight finish, or `db.close()` hangs.
      await settle();
    }
  });
}
