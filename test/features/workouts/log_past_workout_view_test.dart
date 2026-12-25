import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/features/workouts/data/workouts_repository.dart';
import 'package:herculex/features/workouts/presentation/views/active_workout_view.dart';
import 'package:herculex/features/workouts/presentation/views/log_past_workout_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
import '../../support/go_router_test_harness.dart';
import '../../support/test_database.dart';

void main() {
  final now = DateTime(2026, 12, 19, 18, 7);
  late AppDatabase db;

  setUp(() async => db = await openTestDatabase());
  tearDown(() => db.close());

  Future<void> open(WidgetTester t) async {
    // Wider than a phone: the editor's rows overflow in the test font.
    t.view.physicalSize = const Size(1800, 2556);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final clock = FakeClock(now);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final harness = GoRouterTestHarness(
      home: (context) => Scaffold(
        body: TextButton(
          onPressed: () => context.push('/log'),
          child: const Text('open'),
        ),
      ),
      stubRoutes: {'/log': (_, _) => const LogPastWorkoutView()},
    );
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(clock),
          // No health store in a test: the plain estimator is enough.
          workoutsRepositoryProvider.overrideWithValue(
            WorkoutsRepository(db, clock),
          ),
        ],
        child: harness.app,
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
  }

  Future<List<WorkoutSessionData>> saved() =>
      db.select(db.workoutSessions).get();

  Future<void> settle(WidgetTester t, [int frames = 10]) async {
    for (var i = 0; i < frames; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  /// Database work started on the test's clock only finishes while frames are
  /// pumped; awaiting it directly would wait forever.
  Future<T> complete<T>(WidgetTester t, Future<T> work) async {
    T? result;
    var done = false;
    work.then((value) {
      result = value;
      done = true;
    });
    for (var i = 0; i < 200 && !done; i++) {
      await settle(t, 1);
    }
    expect(done, isTrue, reason: 'the database work did not finish');
    return result as T;
  }

  /// The form closes itself once the workout is saved.
  Future<void> untilClosed(WidgetTester t) async {
    for (var i = 0; i < 200 && find.text('open').evaluate().isEmpty; i++) {
      await settle(t, 1);
    }
    expect(find.text('open'), findsOneWidget);
  }

  testWidgets('Log saves the chosen type and calories and closes', (t) async {
    await open(t);
    expect(find.text('Sat, 19 Dec 2026'), findsOneWidget);
    expect(find.text('60 min'), findsOneWidget);

    await t.tap(find.byKey(const ValueKey('past-style-running')));
    await t.enterText(find.byKey(const ValueKey('past-kcal')), '420');
    await t.ensureVisible(find.text('Log workout'));
    await t.tap(find.text('Log workout'));
    await t.pumpAndSettle();

    final rows = await saved();
    expect(rows, hasLength(1));
    expect(rows.single.name, 'Running');
    expect(rows.single.caloriesBurned, 420);
    expect(rows.single.startedAt, DateTime(2026, 12, 19, 17, 5));
    expect(rows.single.endedAt, DateTime(2026, 12, 19, 18, 5));
    expect(find.text('open'), findsOneWidget);
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('sets left in the editor are saved as done', (t) async {
    await open(t);

    await t.ensureVisible(find.text('Add exercises and sets'));
    await t.tap(find.text('Add exercises and sets'));
    await settle(t);
    expect(find.byType(ActiveWorkoutView), findsOneWidget);
    // The workout exists already, and is not the live one.
    final row = (await complete(t, saved())).single;
    expect(row.endedAt, isNotNull);

    // What picking an exercise in the editor writes: an unticked set.
    final repo = WorkoutsRepository(db, FakeClock(now));
    final exercise = await complete(
      t,
      (db.select(db.exerciseCatalog)..limit(1)).getSingle(),
    );
    final added = await complete(
      t,
      repo.addExerciseToSession(sessionId: row.id, exerciseId: exercise.id),
    );
    await complete(
      t,
      repo.addSet(workoutExerciseId: added, weightKg: 60, reps: 8),
    );
    await settle(t);

    await t.tap(find.text('Done'));
    await untilClosed(t);

    final sets = await complete(t, db.select(db.setEntries).get());
    expect(sets.where((s) => s.reps == 8).single.isCompleted, isTrue);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 8));
  });

  // iOS may end an app in the background without asking it again.
  testWidgets('filled sets count already when the app is left', (t) async {
    await open(t);
    await t.ensureVisible(find.text('Add exercises and sets'));
    await t.tap(find.text('Add exercises and sets'));
    await settle(t);
    final row = (await complete(t, saved())).single;

    final repo = WorkoutsRepository(db, FakeClock(now));
    final exercise = await complete(
      t,
      (db.select(db.exerciseCatalog)..limit(1)).getSingle(),
    );
    final added = await complete(
      t,
      repo.addExerciseToSession(sessionId: row.id, exerciseId: exercise.id),
    );
    await complete(
      t,
      repo.addSet(workoutExerciseId: added, weightKg: 60, reps: 8),
    );
    await settle(t);

    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await settle(t);
    final sets = await complete(t, db.select(db.setEntries).get());
    expect(sets.where((s) => s.reps == 8).single.isCompleted, isTrue);

    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.tap(find.text('Done'));
    await untilClosed(t);
    // Reading back also lets the closing writes finish before the teardown.
    final closed = await complete(t, db.select(db.setEntries).get());
    expect(closed.single.completedAt, row.endedAt);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 8));
  });

  // Distance has no save on focus loss: the field saves as it leaves the
  // screen, which is after the editor has already been popped.
  testWidgets('a distance typed just before swiping back is kept', (t) async {
    await open(t);
    await t.ensureVisible(find.text('Add exercises and sets'));
    await t.tap(find.text('Add exercises and sets'));
    await settle(t);
    final row = (await complete(t, saved())).single;

    final repo = WorkoutsRepository(db, FakeClock(now));
    final exercise = await complete(
      t,
      (db.select(db.exerciseCatalog)
            ..where((e) => e.loggingMetric.equals('distance'))
            ..limit(1))
          .getSingle(),
    );
    final added = await complete(
      t,
      repo.addExerciseToSession(sessionId: row.id, exerciseId: exercise.id),
    );
    await complete(
      t,
      repo.addSet(workoutExerciseId: added, weightKg: 0, reps: 0),
    );
    await settle(t);

    await t.enterText(find.byType(TextField).first, '5');
    await t.binding.handlePopRoute();
    await untilClosed(t);

    final sets = await complete(t, db.select(db.setEntries).get());
    expect(
      sets.where((s) => (s.distanceM ?? 0) > 0 && s.isCompleted),
      hasLength(1),
    );
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 8));
  });

  testWidgets('a workout ending in the future is not saved', (t) async {
    await open(t);

    await t.tap(find.byKey(const ValueKey('past-duration')));
    await t.pumpAndSettle();
    await t.tap(find.text('120m'));
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Log workout'));
    await t.tap(find.text('Log workout'));
    await t.pumpAndSettle();

    expect(find.byKey(const ValueKey('past-problem')), findsOneWidget);
    expect(await saved(), isEmpty);
  });
}
