import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/dashboard/domain/calendar_day_summary.dart';
import 'package:herculex/features/dashboard/presentation/widgets/calendar_day_details.dart';
import 'package:herculex/features/dashboard/presentation/widgets/workout_calendar_card.dart';
import 'package:herculex/features/dashboard/presentation/workout_calendar_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_clock.dart';
import '../support/test_database.dart';

// A Wednesday; its week is Dec 7 – 13.
final _now = DateTime(2026, 12, 9, 12);
const _today = 'Today · Wednesday, Dec 9';

void main() {
  late AppDatabase db;

  setUp(() async {
    db = await openTestDatabase();
    for (final (name, day) in [
      ('Leg day', DateTime(2026, 12, 2, 18)),
      ('Push day', DateTime(2026, 11, 18, 18)),
    ]) {
      await db
          .into(db.workoutSessions)
          .insert(
            WorkoutSessionsCompanion.insert(
              name: Value(name),
              startedAt: day,
              endedAt: Value(day.add(const Duration(hours: 1))),
            ),
          );
    }
  });

  tearDown(() => db.close());

  Future<void> run(
    WidgetTester tester,
    Widget home,
    Future<void> Function() check,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    // A tall phone, so the month and the day under it are both on screen.
    addTearDown(tester.view.reset);
    tester.view.physicalSize =
        const Size(420, 1100) * tester.view.devicePixelRatio;
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => home),
        GoRoute(
          path: AppRoutes.workoutCalendar,
          builder: (_, _) => const Scaffold(body: Text('calendar screen')),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(FakeClock(_now)),
        ],
        child: MaterialApp.router(routerConfig: router),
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

  const card = Scaffold(
    body: SingleChildScrollView(child: WorkoutCalendarCard()),
  );

  Future<void> swipe(WidgetTester tester, Finder on, double dx) async {
    await tester.fling(on, Offset(dx, 0), 1000);
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder on) async {
    await tester.tap(on);
    await tester.pumpAndSettle();
  }

  group('Home card', () {
    testWidgets('a swipe moves a week and Today brings it back', (
      tester,
    ) async {
      await run(tester, card, () async {
        expect(find.text('Dec 7 – 13'), findsOneWidget);
        expect(find.text('Today'), findsNothing);

        await swipe(tester, find.text(_today), 300);

        expect(find.text('Nov 30 – Dec 6'), findsOneWidget);
        expect(find.text('Wednesday, Dec 2'), findsOneWidget);
        expect(find.textContaining('Leg day'), findsOneWidget);

        await tap(tester, find.text('Today'));

        expect(find.text(_today), findsOneWidget);
        expect(find.text('Today'), findsNothing);
      });
    });

    testWidgets('the arrows move weeks too', (tester) async {
      await run(tester, card, () async {
        await tap(tester, find.byTooltip('Next week'));
        expect(find.text('Dec 14 – 20'), findsOneWidget);

        await swipe(tester, find.text('Wednesday, Dec 16'), -300);
        expect(find.text('Dec 21 – 27'), findsOneWidget);

        await tap(tester, find.byTooltip('Previous week'));
        expect(find.text('Dec 14 – 20'), findsOneWidget);
      });
    });

    testWidgets('in day view a swipe moves one day', (tester) async {
      await run(tester, card, () async {
        await tap(tester, find.text('Day'));
        await swipe(tester, find.text(_today), 300);

        expect(find.text('Tuesday, Dec 8'), findsOneWidget);

        await tap(tester, find.text('Today'));
        expect(find.text(_today), findsOneWidget);
      });
    });

    testWidgets('tapping the title opens the month', (tester) async {
      await run(tester, card, () async {
        await tap(tester, find.text('Workout Calendar'));

        expect(find.text('calendar screen'), findsOneWidget);
      });
    });
  });

  group('month screen', () {
    Finder day(String iso) => find.byKey(ValueKey('calendar-day-$iso'));

    testWidgets('marks trained days and lists the tapped one', (tester) async {
      await run(tester, const WorkoutCalendarView(), () async {
        expect(find.text('December 2026'), findsOneWidget);
        expect(find.text(_today), findsOneWidget);
        expect(
          find.descendant(
            of: day('2026-12-02'),
            matching: find.byWidgetPredicate(
              (w) => w is CalendarMarkDot && w.mark == CalendarDayMark.done,
            ),
          ),
          findsOneWidget,
        );

        await tap(tester, day('2026-12-02'));

        expect(find.text('Wednesday, Dec 2'), findsOneWidget);
        expect(find.textContaining('Leg day'), findsOneWidget);
      });
    });

    testWidgets('moves between months and Today returns', (tester) async {
      await run(tester, const WorkoutCalendarView(), () async {
        await tap(tester, find.byTooltip('Previous month'));
        expect(find.text('November 2026'), findsOneWidget);
        expect(find.text('Sunday, Nov 1'), findsOneWidget);

        await tap(tester, day('2026-11-18'));
        expect(find.textContaining('Push day'), findsOneWidget);

        await swipe(tester, day('2026-11-18'), -300);
        expect(find.text('December 2026'), findsOneWidget);
        expect(find.text(_today), findsOneWidget);

        await tap(tester, find.byTooltip('Next month'));
        expect(find.text('January 2027'), findsOneWidget);

        await tap(tester, find.text('Today'));
        expect(find.text('December 2026'), findsOneWidget);
        expect(find.text(_today), findsOneWidget);
      });
    });
  });
}
