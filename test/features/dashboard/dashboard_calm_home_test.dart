import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/coach/application/coach_providers.dart';
import 'package:herculex/features/coach/domain/coach_day.dart';
import 'package:herculex/features/coach/domain/coach_item.dart';
import 'package:herculex/features/dashboard/application/dashboard_providers.dart';
import 'package:herculex/features/dashboard/domain/dashboard_config.dart';
import 'package:herculex/features/dashboard/domain/home_greeting.dart';
import 'package:herculex/features/dashboard/presentation/dashboard_view.dart';
import 'package:herculex/features/dashboard/presentation/widgets/home_focus_card.dart';
import 'package:herculex/features/dashboard/presentation/widgets/home_greeting_card.dart';
import 'package:herculex/features/dashboard/presentation/widgets/home_makeover_header.dart';
import 'package:herculex/features/dashboard/presentation/widgets/home_today_tiles.dart';
import 'package:herculex/features/shell/main_scaffold.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
import '../../support/home_fixtures.dart' show workout;
import '../../support/test_database.dart';

void main() {
  late AppDatabase db;
  setUp(() async => db = await openTestDatabase());

  final header = RegExp(r'GOOD (MORNING|AFTERNOON|EVENING)');

  Future<(ProviderContainer, List<String>)> pumpHome(
    WidgetTester tester,
    HxDesign design, {
    bool editing = false,
    CoachDay? coachDay,
    bool hasWorkout = false,
  }) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final config = DashboardConfig([
      for (final type in DashboardWidgetType.values)
        DashboardWidgetConfig([
          type,
        ], visible: type == DashboardWidgetType.quickScan),
    ]);
    SharedPreferences.setMockInitialValues({
      'dashboard_config_v1': config.encode(),
      'dashboard_labs_promoted_v1': true,
    });
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        appDatabaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(FakeClock(DateTime(2026, 12, 8, 12))),
        if (coachDay != null) ...[
          coachDayProvider.overrideWith((ref) async => coachDay),
          coachShownRecorderProvider.overrideWithValue((_) async {}),
        ],
        if (hasWorkout)
          todaysScheduledWorkoutsProvider.overrideWith(
            (ref) => Stream.value([workout('Legs & glutes')]),
          ),
      ],
    );
    container.read(dashboardEditModeProvider.notifier).state = editing;
    final pushed = <String>[];
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const DashboardView()),
        GoRoute(
          path: AppRoutes.plannedWorkoutPreview,
          builder: (_, state) =>
              Scaffold(body: Text('Workout ${state.pathParameters['id']}')),
        ),
        GoRoute(
          path: AppRoutes.recovery,
          builder: (_, _) {
            pushed.add(AppRoutes.recovery);
            return const Scaffold(body: Text('recovery page'));
          },
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          routerConfig: router,
          theme: AppTheme.buildTheme(
            Brightness.light,
            AppColorTheme.classicBlue,
            design,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    return (container, pushed);
  }

  // The day and sleep-day providers keep a timer until their container goes.
  Future<void> close(WidgetTester tester, ProviderContainer c) async {
    await tester.pumpWidget(const SizedBox.shrink());
    c.dispose();
    await tester.pump(const Duration(seconds: 8));
    // Drift closes on the real event loop, not the test's fake one.
    await tester.runAsync(db.close);
  }

  testWidgets('standard home has no greeting card and no tiles', (t) async {
    final (c, _) = await pumpHome(t, HxDesign.standard);
    expect(find.byType(HomeGreetingCard), findsNothing);
    expect(find.byType(HomeTodayTiles), findsNothing);
    expect(
      find.byWidgetPredicate((w) => w is Text && header.hasMatch(w.data ?? '')),
      findsOneWidget,
    );
    await close(t, c);
  });

  testWidgets('sage home shows the card and four tiles, and the old header '
      'text is gone', (t) async {
    final (c, _) = await pumpHome(t, HxDesign.sage);
    expect(find.byType(HomeGreetingCard), findsOneWidget);
    expect(find.byType(HomeTodayTiles), findsOneWidget);
    for (final label in ['SLEEP', 'TRAINING', 'FOOD', 'STEPS']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(
      find.byWidgetPredicate((w) => w is Text && header.hasMatch(w.data ?? '')),
      findsNothing,
    );
    // The tune and avatar buttons stay reachable.
    expect(find.byTooltip('Customize dashboard'), findsOneWidget);
    await close(t, c);
  });

  testWidgets('hidden while editing', (t) async {
    final (c, _) = await pumpHome(t, HxDesign.sage, editing: true);
    expect(find.byType(HomeGreetingCard), findsNothing);
    expect(find.byType(HomeTodayTiles), findsNothing);
    await close(t, c);
  });

  testWidgets('Frost leads with the actionable call for the coach subject', (
    t,
  ) async {
    const coachDay = CoachDay(
      subject: CoachItem(
        id: 'sleep-story',
        domain: CoachDomain.sleep,
        kind: CoachKind.subject,
        priority: 92,
        certainty: CoachCertainty.measured,
        headline: 'Go to bed earlier today',
        body: 'Shorter sleep last night',
        cooldownKey: 'sleep-story',
      ),
      calls: [
        CoachItem(
          id: 'sleep-action',
          domain: CoachDomain.sleep,
          kind: CoachKind.tip,
          priority: 70,
          certainty: CoachCertainty.measured,
          headline: 'Bed by 21:40',
          body: 'Your last few nights were short.',
          cooldownKey: 'sleep-action',
          action: CoachOpenRoute('Open Sleep', AppRoutes.sleep),
        ),
      ],
    );
    final (c, _) = await pumpHome(
      t,
      HxDesign.frost,
      coachDay: coachDay,
      hasWorkout: true,
    );
    final hero = find.byType(HomeFocusCard);
    expect(
      find.descendant(of: hero, matching: find.text('Bed by 21:40')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: hero, matching: find.text('Open Sleep')),
      findsOneWidget,
    );
    expect(
      t.getRect(hero).bottom,
      lessThan(t.getTopLeft(find.text('SLEEP')).dy),
    );
    expect(find.text('Go to bed earlier today'), findsNothing);
    await close(t, c);
  });

  testWidgets('the scheduled workout leads when there is no coach action', (
    t,
  ) async {
    final (c, _) = await pumpHome(
      t,
      HxDesign.ink,
      coachDay: const CoachDay(),
      hasWorkout: true,
    );
    final hero = find.byType(HomeFocusCard);
    expect(
      find.descendant(of: hero, matching: find.text('Legs & glutes')),
      findsOneWidget,
    );
    await t.tap(find.text('Open workout'));
    await t.pumpAndSettle();
    expect(find.text('Workout 1'), findsOneWidget);
    await close(t, c);
  });

  testWidgets('tapping the card action pushes the target route', (t) async {
    final (c, pushed) = await pumpHome(t, HxDesign.sage);
    // Noon, nothing planned: the rest-day card, which leads to Recovery.
    await t.tap(find.text('See recovery'));
    await t.pump(const Duration(seconds: 1));
    expect(pushed, [AppRoutes.recovery]);
    await close(t, c);
  });

  group('where a target leads', () {
    test('pushed pages', () {
      expect(
        homeGreetingRoute(HomeGreetingTarget.recovery),
        AppRoutes.recovery,
      );
      expect(homeGreetingRoute(HomeGreetingTarget.sleep), AppRoutes.sleep);
      expect(homeGreetingRoute(HomeGreetingTarget.steps), AppRoutes.steps);
    });

    test('main tabs', () {
      expect(homeGreetingRoute(HomeGreetingTarget.workouts), isNull);
      expect(homeGreetingTab(HomeGreetingTarget.workouts), MainTab.train);
      expect(homeGreetingTab(HomeGreetingTarget.nutrition), MainTab.food);
      expect(homeGreetingTab(HomeGreetingTarget.recovery), isNull);
    });

    testWidgets('a tab target switches the tab', (t) async {
      final (c, _) = await pumpHome(t, HxDesign.sage);
      final ctx = t.element(find.byType(DashboardView));
      goToHomeTarget(ctx, HomeGreetingTarget.nutrition);
      expect(c.read(mainTabIndexProvider), MainTab.food.index);
      await close(t, c);
    });
  });
}
