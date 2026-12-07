import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health/health.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/health/application/health_providers.dart';
import 'package:herculex/features/health/data/health_grant_store.dart';
import 'package:herculex/features/health/data/health_service.dart';
import 'package:herculex/features/workout_import/application/workout_import_providers.dart';
import 'package:herculex/features/workout_import/data/handled_health_workouts_store.dart';
import 'package:herculex/features/workout_import/data/workout_import_repository.dart';
import 'package:herculex/features/workout_import/presentation/health_import_panel.dart';
import 'package:herculex/features/workouts/data/workouts_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_clock.dart';
import '../support/fake_health_adapter.dart';
import '../support/test_database.dart';

final _now = DateTime(2026, 12, 7, 12);

void main() {
  late AppDatabase db;
  late FakeHealthAdapter health;
  late SharedPreferences prefs;

  setUp(() async {
    db = await openTestDatabase();
    health = FakeHealthAdapter([
      workoutPoint('run', start: DateTime(2026, 12, 1, 7)),
      workoutPoint(
        'lift',
        start: DateTime(2026, 12, 3, 18),
        activity: HealthWorkoutActivityType.TRADITIONAL_STRENGTH_TRAINING,
        kcal: 280,
      ),
      workoutPoint(
        'ours',
        start: DateTime(2026, 12, 4, 18),
        sourceId: 'com.ams.herculex',
        sourceName: 'Herculex',
      ),
    ]);
  });

  tearDown(() => db.close());

  Future<void> pump(
    WidgetTester tester, {
    bool granted = true,
    TargetPlatform platform = TargetPlatform.iOS,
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
            PlatformCapabilities(isWeb: false, platform: platform),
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
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: HealthImportPanel()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<List<WorkoutSessionData>> sessions() =>
      db.select(db.workoutSessions).get();

  testWidgets('lists new workouts and writes nothing before confirm', (
    tester,
  ) async {
    await pump(tester);
    expect(find.text('From Apple Health'), findsOneWidget);

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(find.byType(CheckboxListTile), findsNWidgets(2));
    expect(find.text('Running'), findsOneWidget);
    expect(find.text('Strength training'), findsOneWidget);
    expect(find.textContaining('40 min · 410 kcal'), findsOneWidget);
    expect(find.text('Import 2 workouts'), findsOneWidget);
    expect(await sessions(), isEmpty);
    expect(health.authorizationRequests, 0);
    expect(health.lastReadFrom, DateTime(2026, 9, 8, 12), reason: '90 days');
  });

  testWidgets('imports the ticked ones and remembers them', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Running'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Import 1 workout'));
    await tester.pumpAndSettle();

    final saved = await sessions();
    expect(saved.map((s) => s.name), ['Strength training']);
    expect(find.text('Added 1 workout.'), findsOneWidget);
    expect(HandledHealthWorkoutsStore(prefs).ids(), {'lift'});
    expect(
      ProviderScope.containerOf(
        tester.element(find.byType(HealthImportPanel)),
      ).read(importLogProvider).single.workouts,
      1,
    );
  });

  testWidgets('with nothing ticked there is nothing to import', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Running'));
    await tester.tap(find.text('Strength training'));
    await tester.pumpAndSettle();

    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button.onPressed, isNull);
  });

  testWidgets('asks Health first without a grant of its own', (tester) async {
    health.authorize = false;
    await pump(tester, granted: false);

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(health.authorizationRequests, 1);
    expect(health.lastReadFrom, isNull, reason: 'refused: nothing is read');
    expect(find.textContaining('could not read Apple Health'), findsOneWidget);
    expect(await sessions(), isEmpty);
  });

  testWidgets('says so when there is nothing new', (tester) async {
    health.workouts = const [];
    await pump(tester);

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(find.text('No new workouts found.'), findsOneWidget);
    expect(find.byType(CheckboxListTile), findsNothing);
  });

  testWidgets('Android names Health Connect and reads 30 days', (tester) async {
    await pump(tester, platform: TargetPlatform.android);
    expect(find.text('From Health Connect'), findsOneWidget);

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(health.lastReadFrom, DateTime(2026, 11, 7, 12));
  });
}
