import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:health/health.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/app/router/routes.dart';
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
import 'package:herculex/features/workout_scan/presentation/workout_scan_view.dart';
import 'package:herculex/features/workouts/data/workouts_repository.dart';
import 'package:herculex/features/workouts/presentation/views/workout_history_view.dart';
import 'package:herculex/features/workouts/presentation/widgets/found_workout_choices.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_clock.dart';
import '../support/fake_health_adapter.dart';
import '../support/test_database.dart';

final _now = DateTime(2026, 12, 7, 12);
const _title = 'Workout found in Apple Health';
const _twoTitle = '2 workouts found in Apple Health';

GoRouter _router() => GoRouter(
  routes: [
    GoRoute(
      path: '/',
      builder: (_, _) => const Scaffold(body: MissedWorkoutCard()),
    ),
    GoRoute(
      path: AppRoutes.workoutHistory,
      builder: (_, state) =>
          WorkoutHistoryView(sessionId: int.parse(state.pathParameters['id']!)),
    ),
    GoRoute(
      path: AppRoutes.workoutImport,
      builder: (_, _) => const Scaffold(body: Text('import screen')),
    ),
    GoRoute(
      path: AppRoutes.workoutScan,
      builder: (_, state) {
        final args = state.extra! as WorkoutScanArgs;
        return Scaffold(
          body: Text(
            'paste ${args.window!.healthId} ${args.startWithText} '
            '${args.window!.startedAt.hour}',
          ),
        );
      },
    ),
  ],
);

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
        child: MaterialApp.router(routerConfig: _router()),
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

  testWidgets('offers every missed workout of the week, added in one tap', (
    tester,
  ) async {
    await run(tester, () async {
      expect(find.text(_twoTitle), findsOneWidget);
      expect(find.text('Running'), findsOneWidget);
      expect(find.text('Strength training'), findsOneWidget);
      expect(find.textContaining('40 min · 410 kcal'), findsNWidgets(2));
      expect(await sessions(), isEmpty);
      expect(health.lastReadFrom, DateTime(2026, 11, 30, 12), reason: '7 days');

      await tester.tap(find.text('Add all 2'));
      await tester.pumpAndSettle();

      expect((await sessions()).map((s) => s.name).toSet(), {
        'Running',
        'Strength training',
      });
      expect(find.text('Running'), findsNothing);
      expect(HandledHealthWorkoutsStore(prefs).ids(), {'run', 'lift'});
    });
  });

  testWidgets('a single one is added with one tap', (tester) async {
    health.workouts = [workoutPoint('run', start: DateTime(2026, 12, 6, 7))];
    await run(tester, () async {
      expect(find.text(_title), findsOneWidget);
      expect(find.text('Recorded by Strava'), findsOneWidget);

      await tester.tap(find.text('Save without exercises'));
      await tester.pumpAndSettle();

      expect((await sessions()).map((s) => s.name), ['Running']);
      expect(find.text(_title), findsNothing);
    });
  });

  testWidgets('Pick exercises adds the workout, then opens it', (tester) async {
    health.workouts = [workoutPoint('run', start: DateTime(2026, 12, 6, 7))];
    await run(tester, () async {
      await tester.tap(find.text('Pick exercises'));
      await tester.pumpAndSettle();

      expect((await sessions()).map((s) => s.name), ['Running']);
      expect(find.byType(WorkoutHistoryView), findsOneWidget);
      expect(find.text('What did you do?'), findsOneWidget);
    });
  });

  testWidgets('Paste text opens the text page on that workout', (tester) async {
    health.workouts = [workoutPoint('run', start: DateTime(2026, 12, 6, 7))];
    await run(tester, () async {
      await tester.tap(find.text('Paste text from another app'));
      await tester.pumpAndSettle();
      expect(find.text('paste run true 7'), findsOneWidget);
      // Nothing is imported until the pasted workout is logged.
      expect(await sessions(), isEmpty);
    });
  });

  testWidgets('one of several opens the same choices for it alone', (
    tester,
  ) async {
    await run(tester, () async {
      expect(find.byType(FoundWorkoutChoices), findsNothing);
      expect(find.text('Add all 2'), findsOneWidget);

      await tester.tap(find.text('Running'));
      await tester.pumpAndSettle();
      expect(find.byType(FoundWorkoutChoices), findsOneWidget);
      await tester.tap(find.text('Save without exercises'));
      await tester.pumpAndSettle();

      expect((await sessions()).map((s) => s.name), ['Running']);
      expect(find.text(_title), findsOneWidget, reason: 'the other one stays');
      expect(find.text('Strength training'), findsOneWidget);
    });
  });

  testWidgets('a template is picked before anything is added', (tester) async {
    health.workouts = [workoutPoint('run', start: DateTime(2026, 12, 6, 7))];
    await db
        .into(db.workoutTemplates)
        .insert(WorkoutTemplatesCompanion.insert(name: 'Push Day'));
    await run(tester, () async {
      await tester.tap(find.text('I did one of my templates'));
      await tester.pumpAndSettle();
      expect(find.text('Push Day'), findsOneWidget);
      expect(await sessions(), isEmpty);

      // Backing out leaves the card as it was.
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(await sessions(), isEmpty);
      expect(find.text(_title), findsOneWidget);
    });
  });

  testWidgets('a long list is cut short but added whole', (tester) async {
    health.workouts = [
      for (var day = 1; day <= 5; day++)
        workoutPoint('run$day', start: DateTime(2026, 12, day, 7)),
    ];
    await run(tester, () async {
      expect(find.text('Running'), findsNWidgets(3));
      expect(find.text('+2 more'), findsOneWidget);

      await tester.tap(find.text('Add all 5'));
      await tester.pumpAndSettle();

      expect(await sessions(), hasLength(5));
    });
  });

  testWidgets('closing it drops everything it listed', (tester) async {
    await run(tester, () async {
      await tester.tap(find.byTooltip('Dismiss'));
      await tester.pumpAndSettle();

      expect(find.text(_twoTitle), findsNothing);
      expect(find.text(_title), findsNothing);
      expect(await sessions(), isEmpty);
      expect(HandledHealthWorkoutsStore(prefs).ids(), {'run', 'lift'});
    });
  });

  testWidgets('See all opens the import screen', (tester) async {
    await run(tester, () async {
      await tester.tap(find.text('See all'));
      await tester.pumpAndSettle();

      expect(find.text('import screen'), findsOneWidget);
      expect(await sessions(), isEmpty);
    });
  });

  testWidgets('without a grant of its own it reads and asks nothing', (
    tester,
  ) async {
    await run(tester, granted: false, () async {
      expect(find.text(_twoTitle), findsNothing);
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
        length: const Duration(seconds: 50),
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
      expect(find.text(_twoTitle), findsNothing);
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
