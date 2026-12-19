// The wind-down screen: a slow breathing circle that is the app's only loop.
// It stops when the screen is left, when the app goes to the background and
// when the phone asks for no motion; "I'm done" saves nothing.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/router/router.dart' show nativeOnlyRoutes;
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/features/sleep/data/bedtime_reminder_scheduler.dart';
import 'package:herculex/features/sleep/domain/intelligence/tonight_outlook.dart';
import 'package:herculex/features/sleep/domain/sleep_outlook_notification_payload.dart';
import 'package:herculex/features/sleep/presentation/views/sleep_tracking_view.dart';
import 'package:herculex/features/sleep/presentation/views/sleep_wind_down_view.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_breathing_guide.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_tonight_outlook_card.dart';
import 'package:herculex/services/platform/workout_notification_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../../support/sleep_page_harness.dart';
import '../notifications/notification_schedulers_test.dart'
    show FakeLocalNotificationsPlugin;

/// The two transforms the guide moves: the halo, then the core.
List<double> _scales(WidgetTester tester) => tester
    .widgetList<Transform>(
      find.descendant(
        of: find.byType(SleepBreathingGuide),
        matching: find.byType(Transform),
      ),
    )
    .map((t) => t.transform.storage[0])
    .toList();

Widget _app({bool reduceMotion = false, String start = '/home'}) {
  final router = GoRouter(
    initialLocation: start,
    routes: [
      GoRoute(
        path: '/home',
        builder: (context, _) => Scaffold(
          body: TextButton(
            onPressed: () => context.push(AppRoutes.sleepWindDown),
            child: const Text('open'),
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.sleep,
        builder: (_, _) => const Scaffold(body: Text('sleep tab')),
      ),
      GoRoute(
        path: AppRoutes.sleepWindDown,
        builder: (_, _) => const SleepWindDownView(),
      ),
    ],
  );
  return MediaQuery(
    data: MediaQueryData(disableAnimations: reduceMotion),
    child: MaterialApp.router(theme: AppTheme.darkTheme, routerConfig: router),
  );
}

/// Lets a page transition finish. `pumpAndSettle` would wait for ever while
/// the breathing loop runs.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

TonightOutlook _outlook() => TonightOutlook(
  exposuresToday: const {},
  expected: const [],
  research: const [],
  suggestedBedtime: DateTime(2026, 12, 19, 22, 30),
  debtHours: 0,
  suggestions: const [],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tz.initializeTimeZones();
  tz.setLocalLocation(tz.getLocation('UTC'));

  group('the breathing loop', () {
    testWidgets('swells over 4 s and settles over 6 s', (tester) async {
      await tester.pumpWidget(_app(start: AppRoutes.sleepWindDown));
      await tester.pump();

      final empty = _scales(tester).last;
      await tester.pump(const Duration(seconds: 4));
      final full = _scales(tester).last;
      await tester.pump(const Duration(seconds: 6));
      final settled = _scales(tester).last;

      expect(empty, closeTo(SleepBreathingGuide.smallestScale, 0.02));
      expect(full, closeTo(1, 0.02));
      expect(settled, closeTo(SleepBreathingGuide.smallestScale, 0.02));
    });

    testWidgets('the cue follows the breath', (tester) async {
      await tester.pumpWidget(_app(start: AppRoutes.sleepWindDown));
      await tester.pump();
      expect(find.text('Breathe in'), findsOneWidget);

      await tester.pump(const Duration(seconds: 5));
      expect(find.text('Breathe out'), findsOneWidget);

      await tester.pump(const Duration(seconds: 5));
      expect(find.text('Breathe in'), findsOneWidget);
    });

    testWidgets('only transform and opacity move', (tester) async {
      await tester.pumpWidget(_app(start: AppRoutes.sleepWindDown));
      await tester.pump();
      final size = tester.getSize(find.byType(SleepBreathingGuide));

      await tester.pump(const Duration(seconds: 2));
      expect(tester.getSize(find.byType(SleepBreathingGuide)), size);
      expect(
        find.descendant(
          of: find.byType(SleepBreathingGuide),
          matching: find.byType(Opacity),
        ),
        findsWidgets,
      );
    });

    testWidgets('stops when the app goes to the background', (tester) async {
      await tester.pumpWidget(_app(start: AppRoutes.sleepWindDown));
      await tester.pump();
      expect(tester.hasRunningAnimations, isTrue);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(tester.hasRunningAnimations, isFalse);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(tester.hasRunningAnimations, isTrue);
    });

    testWidgets('stops when the screen is left', (tester) async {
      await tester.pumpWidget(_app());
      await tester.tap(find.text('open'));
      await _settle(tester);
      expect(find.byType(SleepBreathingGuide), findsOneWidget);
      expect(tester.hasRunningAnimations, isTrue);

      await tester.tap(find.text("I'm done"));
      await _settle(tester);

      expect(find.byType(SleepBreathingGuide), findsNothing);
      expect(tester.hasRunningAnimations, isFalse);
    });
  });

  group('Reduce Motion', () {
    testWidgets('shows a still circle and a text cue', (tester) async {
      await tester.pumpWidget(
        _app(reduceMotion: true, start: AppRoutes.sleepWindDown),
      );
      await tester.pump();
      final first = _scales(tester);

      expect(tester.hasRunningAnimations, isFalse);
      expect(find.text(SleepBreathingGuide.stillCue), findsOneWidget);
      expect(find.text('Breathe in'), findsNothing);

      await tester.pump(const Duration(seconds: 5));
      expect(_scales(tester), first);
    });
  });

  group('leaving', () {
    testWidgets('"I\'m done" goes back and saves nothing', (tester) async {
      await tester.pumpWidget(_app());
      await tester.tap(find.text('open'));
      await _settle(tester);
      expect(find.text('Wind down'), findsOneWidget);

      await tester.tap(find.text("I'm done"));
      await _settle(tester);

      expect(find.text('open'), findsOneWidget);
      // The screen reads no provider, so this tree has no ProviderScope.
    });

    testWidgets('opened first (from a notification) it lands on Sleep', (
      tester,
    ) async {
      await tester.pumpWidget(_app(start: AppRoutes.sleepWindDown));
      await tester.pump();

      await tester.tap(find.text("I'm done"));
      await _settle(tester);

      expect(find.text('sleep tab'), findsOneWidget);
    });
  });

  group('reaching it', () {
    test('the route is a constant and works without a health store', () {
      expect(AppRoutes.sleepWindDown, '/sleep/wind-down');
      expect(nativeOnlyRoutes, isNot(contains(AppRoutes.sleepWindDown)));
    });

    testWidgets('Wind down opens from Sleep without an outlook', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final container = await pumpSleepPage(
        tester,
        prefs: await SharedPreferences.getInstance(),
      );
      final router = GoRouter(
        initialLocation: AppRoutes.sleep,
        routes: [
          GoRoute(
            path: AppRoutes.sleep,
            builder: (_, _) => const SleepTrackingView(),
          ),
          GoRoute(
            path: AppRoutes.sleepWindDown,
            builder: (_, _) => const SleepWindDownView(),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Wind down'));
      await _settle(tester);
      expect(find.byType(SleepBreathingGuide), findsOneWidget);
    });

    testWidgets('the outlook does not duplicate Wind down', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: SingleChildScrollView(
              child: SleepTonightOutlookCard(outlook: _outlook(), use24h: true),
            ),
          ),
        ),
      );

      expect(find.text('Wind down'), findsNothing);
    });

    test(
      'the bedtime reminder (id 4102) carries the wind-down payload',
      () async {
        final plugin = FakeLocalNotificationsPlugin();
        final ok = await BedtimeReminderScheduler(
          plugin,
        ).schedule(at: DateTime(2026, 12, 19, 22, 15), body: 'Bed by 22:45');

        expect(ok, isTrue);
        final call = plugin.scheduledCalls.single;
        expect(call['id'], 4102);
        expect(call['id'], BedtimeReminderScheduler.notifId);
        expect(call['title'], 'Time to wind down');
        expect(call['payload'], sleepWindDownNotificationPayload);
        expect(call['payload'], isNot(sleepOutlookNotificationPayload));
      },
    );

    test('a tap on the reminder is routed to the wind-down screen', () async {
      var windDown = 0;
      var outlook = 0;
      WorkoutNotificationService.onSleepWindDownTap = () async => windDown++;
      WorkoutNotificationService.onSleepOutlookTap = () async => outlook++;
      addTearDown(() {
        WorkoutNotificationService.onSleepWindDownTap = null;
        WorkoutNotificationService.onSleepOutlookTap = null;
      });

      expect(
        await WorkoutNotificationService.dispatchSleepWindDownPayload(
          sleepWindDownNotificationPayload,
        ),
        isTrue,
      );
      expect(windDown, 1);
      expect(
        await WorkoutNotificationService.dispatchSleepWindDownPayload(
          sleepOutlookNotificationPayload,
        ),
        isFalse,
      );
      expect(windDown, 1);
      // The evening outlook still opens the Sleep page, not this screen.
      await WorkoutNotificationService.dispatchSleepOutlookPayload(
        sleepOutlookNotificationPayload,
      );
      expect(outlook, 1);
      expect(windDown, 1);
    });
  });
}
