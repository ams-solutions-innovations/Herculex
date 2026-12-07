import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/workout_import/data/workout_import_repository.dart';
import 'package:herculex/features/workout_import/domain/health_workout.dart';
import 'package:herculex/features/workout_import/domain/imported_workout.dart';
import 'package:herculex/features/workouts/data/workouts_repository.dart';
import 'package:herculex/features/workouts/presentation/views/workout_history_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_clock.dart';
import '../support/test_database.dart';

const _syncTooltip = 'Sync with Health Connect';

void main() {
  late AppDatabase db;

  setUp(() async => db = await openTestDatabase());
  tearDown(() => db.close());

  Future<void> open(
    WidgetTester tester,
    int sessionId,
    Future<void> Function() check,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(FakeClock(DateTime(2026, 12, 7))),
        ],
        child: MaterialApp(home: WorkoutHistoryView(sessionId: sessionId)),
      ),
    );
    try {
      await tester.pumpAndSettle();
      await check();
    } finally {
      // Drift streams must be gone before the database closes.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    }
  }

  testWidgets('a health entry shows its summary and cannot be sent back', (
    tester,
  ) async {
    final start = DateTime(2026, 12, 1, 7);
    await WorkoutImportRepository(
      db,
      WorkoutsRepository(db, FakeClock(DateTime(2026, 12, 7))),
    ).importWorkouts(ImportSource.appleHealth, [
      HealthWorkout(
        id: 'run',
        activity: 'Running',
        start: start,
        end: start.add(const Duration(minutes: 40)),
        kcal: 410,
        distanceM: 7234,
        appId: 'com.strava',
        appName: 'Strava',
      ).toImported(),
    ]);
    final id = (await db.select(db.workoutSessions).getSingle()).id;

    await open(tester, id, () async {
      expect(find.text('Imported from Apple Health'), findsOneWidget);
      expect(find.text('Recorded by Strava'), findsOneWidget);
      expect(find.text('Distance: 7.23 km'), findsOneWidget);
      expect(find.text('40 min · 410 kcal'), findsOneWidget);
      expect(find.text('Tuesday, Dec 1, 2026 · 07:00'), findsOneWidget);
      expect(find.byTooltip(_syncTooltip), findsNothing);
      expect(
        find.byKey(const ValueKey('workout-report-card')),
        findsNothing,
      );
      expect(
        find.text('No exercises recorded for this session.'),
        findsNothing,
      );
      expect(find.byTooltip('Delete Workout'), findsOneWidget);
    });
  });

  testWidgets('a workout logged here keeps sync and report', (tester) async {
    final id = await db
        .into(db.workoutSessions)
        .insert(
          WorkoutSessionsCompanion.insert(
            startedAt: DateTime(2026, 12, 2, 18),
            endedAt: Value(DateTime(2026, 12, 2, 19)),
          ),
        );

    await open(tester, id, () async {
      expect(find.byTooltip(_syncTooltip), findsOneWidget);
      expect(
        find.byKey(const ValueKey('workout-report-card')),
        findsOneWidget,
      );
      expect(
        find.text('No exercises recorded for this session.'),
        findsOneWidget,
      );
    });
  });
}
