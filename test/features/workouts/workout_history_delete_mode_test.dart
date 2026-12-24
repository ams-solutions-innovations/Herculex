import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/shell/main_scaffold.dart';
import 'package:herculex/features/workouts/presentation/views/workouts_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
import '../../support/test_database.dart';

void main() {
  late AppDatabase db;
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    db = await openTestDatabase();
  });

  tearDown(() => db.close());

  Future<void> settle(WidgetTester tester, {int frames = 12}) async {
    for (var i = 0; i < frames; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 15)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<List<WorkoutSessionData>> sessions() =>
      db.select(db.workoutSessions).get();

  /// Pumps the Workout tab with one finished workout, in delete mode.
  Future<void> run(
    WidgetTester tester,
    Future<void> Function(ProviderContainer container, List<String> pushed)
    check, {
    double width = 700,
  }) async {
    addTearDown(tester.view.reset);
    tester.view.physicalSize = Size(width, 1400) * tester.view.devicePixelRatio;
    await db
        .into(db.workoutSessions)
        .insert(
          WorkoutSessionsCompanion.insert(
            name: const Value('Push day'),
            startedAt: DateTime(2026, 12, 18, 18),
            endedAt: Value(DateTime(2026, 12, 18, 19)),
          ),
        );
    final pushed = <String>[];
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: WorkoutsView()),
        ),
        GoRoute(
          path: '/workout/history/:id',
          builder: (_, s) {
            pushed.add(s.uri.path);
            return const Scaffold(body: Text('history page'));
          },
        ),
      ],
    );
    addTearDown(router.dispose);
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        appDatabaseProvider.overrideWithValue(db),
        // Its week is the open one only when "now" is in it.
        clockProvider.overrideWithValue(FakeClock(DateTime(2026, 12, 18, 20))),
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    try {
      await settle(tester);
      expect(find.byTooltip('Delete workout'), findsNothing);
      expect(find.text('Done'), findsNothing);
      await tester.longPress(find.text('Push day'));
      await settle(tester, frames: 4);
      expect(find.byTooltip('Delete workout'), findsOneWidget);
      await check(container, pushed);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));
      container.dispose();
      await settle(tester, frames: 4);
    }
  }

  Future<void> expectLeft(List<String> pushed) async {
    expect(find.byTooltip('Delete workout'), findsNothing);
    expect(find.text('Done'), findsNothing);
    expect(find.text('Push day'), findsOneWidget);
    expect(find.text('Delete workout?'), findsNothing);
    expect(await sessions(), hasLength(1));
    expect(pushed, isEmpty);
  }

  for (final width in [400.0, 1000.0]) {
    testWidgets('Done leaves delete mode at $width px', (tester) async {
      await run(tester, width: width, (_, pushed) async {
        await tester.tap(find.text('Done'));
        await settle(tester, frames: 4);
        await expectLeft(pushed);
      });
    });
  }

  testWidgets('a row tap only leaves delete mode', (tester) async {
    await run(tester, (_, pushed) async {
      await tester.tap(find.text('Push day'));
      await settle(tester, frames: 4);
      await expectLeft(pushed);
    });
  });

  testWidgets('system back only leaves delete mode', (tester) async {
    await run(tester, (_, pushed) async {
      await tester.binding.handlePopRoute();
      await settle(tester, frames: 4);
      await expectLeft(pushed);
    });
  });

  testWidgets('switching tab or segment leaves delete mode', (tester) async {
    await run(tester, (container, pushed) async {
      container.read(mainTabIndexProvider.notifier).state = MainTab.food.index;
      await settle(tester, frames: 4);
      await expectLeft(pushed);

      await tester.longPress(find.text('Push day'));
      await settle(tester, frames: 4);
      await tester.tap(find.text('Templates'));
      await settle(tester, frames: 4);
      await tester.tap(find.text('Sessions'));
      await settle(tester, frames: 4);
      await expectLeft(pushed);
    });
  });

  testWidgets('the X still asks first, and Cancel keeps the workout', (
    tester,
  ) async {
    await run(tester, (_, _) async {
      await tester.tap(find.byTooltip('Delete workout'));
      await settle(tester, frames: 4);
      expect(find.text('Delete workout?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await settle(tester, frames: 4);
      expect(await sessions(), hasLength(1));
      expect(find.text('Push day'), findsOneWidget);
    });
  });
}
