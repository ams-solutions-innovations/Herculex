import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/workouts/data/workouts_repository.dart';
import 'package:herculex/features/workouts/presentation/views/workouts_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
import '../../support/test_database.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    db = await openTestDatabase();
  });

  tearDown(() => db.close());

  Future<int> workout(DateTime start, int minutes, {bool finished = true}) => db
      .into(db.workoutSessions)
      .insert(
        WorkoutSessionsCompanion.insert(
          startedAt: start,
          endedAt: finished
              ? Value(start.add(Duration(minutes: minutes)))
              : const Value.absent(),
        ),
      );

  Future<void> settle(WidgetTester tester, {int frames = 12}) async {
    for (var i = 0; i < frames; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 15)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  group('watchHistorySessions', () {
    test('returns every finished workout, newest first', () async {
      final repo = WorkoutsRepository(db, FakeClock(DateTime(2026, 12, 20)));
      for (var day = 1; day <= 30; day++) {
        await workout(DateTime(2026, 11, day, 18), 45);
      }
      await workout(DateTime(2026, 12, 5, 18), 45, finished: false);

      final history = await repo.watchHistorySessions().first;

      expect(history, hasLength(30), reason: 'not capped at 25');
      expect(history.first.startedAt, DateTime(2026, 11, 30, 18));
      expect(history.last.startedAt, DateTime(2026, 11, 1, 18));
    });
  });

  testWidgets(
    'the Sessions list has a header per month with its count and time',
    (tester) async {
      addTearDown(tester.view.reset);
      tester.view.physicalSize =
          const Size(700, 1400) * tester.view.devicePixelRatio;
      await workout(DateTime(2026, 12, 18, 18), 60);
      await workout(DateTime(2026, 12, 2, 7), 45);
      await workout(DateTime(2026, 11, 28, 19), 70);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            appDatabaseProvider.overrideWithValue(db),
          ],
          child: const MaterialApp(home: Scaffold(body: WorkoutsView())),
        ),
      );
      await settle(tester);

      expect(find.text('December 2026'), findsOneWidget);
      expect(find.text('Log past workout'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('history-month-December 2026')),
          matching: find.text('2 workouts · 1 h 45 min'),
        ),
        findsOneWidget,
      );
      expect(find.text('November 2026'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('history-month-November 2026')),
          matching: find.text('1 workout · 1 h 10 min'),
        ),
        findsOneWidget,
      );
      expect(find.text('Import workouts'), findsNothing);

      // Both months are in view, December above November.
      expect(
        tester.getTopLeft(find.text('December 2026')).dy,
        lessThan(tester.getTopLeft(find.text('November 2026')).dy),
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));
      await settle(tester, frames: 4);
    },
  );

  testWidgets('a month header stays pinned while its rows scroll', (
    tester,
  ) async {
    addTearDown(tester.view.reset);
    tester.view.physicalSize =
        const Size(700, 700) * tester.view.devicePixelRatio;
    for (var day = 1; day <= 12; day++) {
      await workout(DateTime(2026, 12, day, 18), 45);
    }
    for (var day = 1; day <= 12; day++) {
      await workout(DateTime(2026, 11, day, 18), 45);
    }

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          appDatabaseProvider.overrideWithValue(db),
        ],
        child: const MaterialApp(home: Scaffold(body: WorkoutsView())),
      ),
    );
    await settle(tester);

    // Scroll well into December: its header must still be on screen, near
    // the top, while November has not arrived yet.
    await tester.drag(
      find.byType(CustomScrollView).last,
      const Offset(0, -900),
    );
    await settle(tester, frames: 4);

    final header = find.text('December 2026');
    expect(header, findsOneWidget);
    expect(tester.getTopLeft(header).dy, lessThan(300));
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 50));
    await settle(tester, frames: 4);
  });
}
