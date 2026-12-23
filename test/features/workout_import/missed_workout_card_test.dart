import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health/health.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/dashboard/presentation/dashboard_view.dart';
import 'package:herculex/features/dashboard/presentation/widgets/home_makeover_header.dart';
import 'package:herculex/features/health/application/health_auto_sync.dart';
import 'package:herculex/features/health/application/health_providers.dart';
import 'package:herculex/features/health/data/health_grant_store.dart';
import 'package:herculex/features/health/data/health_service.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_check_in_card.dart';
import 'package:herculex/features/workout_import/presentation/missed_workout_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
import '../../support/fake_health_adapter.dart';
import '../../support/test_database.dart';

const _title = 'Workout found in Apple Health';

HealthDataPoint _lift(DateTime start) => workoutPoint(
  'lift',
  start: start,
  activity: HealthWorkoutActivityType.TRADITIONAL_STRENGTH_TRAINING,
);

void main() {
  late AppDatabase db;
  late FakeHealthAdapter health;
  late FakeClock clock;

  setUp(() async {
    db = await openTestDatabase();
    health = FakeHealthAdapter();
    clock = FakeClock(DateTime(2026, 12, 7, 18));
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> runHome(
    WidgetTester tester,
    HxDesign design,
    Future<void> Function(ProviderContainer container) check,
  ) async {
    // A phone layout the wide test font does not overflow.
    tester.view.physicalSize = const Size(2100, 2700);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'health_access_granted_v1': true});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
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
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.buildTheme(
            Brightness.light,
            AppColorTheme.classicBlue,
            design,
          ),
          home: const DashboardView(),
        ),
      ),
    );
    try {
      await settle(tester);
      await check(container);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(() async => container.dispose());
      await settle(tester);
      // The day and sleep-day timers go with the container.
      await tester.pump(const Duration(seconds: 8));
      await tester.runAsync(db.close);
    }
  }

  for (final design in HxDesign.values) {
    testWidgets('a found workout is the first card in ${design.name}', (
      tester,
    ) async {
      health.workouts = [_lift(DateTime(2026, 12, 6, 18))];
      await runHome(tester, design, (_) async {
        expect(find.text(_title), findsOneWidget);
        final card = tester.getTopLeft(find.text(_title)).dy;
        final below = [
          if (design == HxDesign.sage) HomeMakeoverHeader,
          SleepCheckInCard,
        ];
        for (final other in below) {
          expect(
            card,
            lessThan(tester.getTopLeft(find.byType(other)).dy),
            reason: '$other must sit below the found workout',
          );
        }
        // Under the name and buttons row, with some air.
        final buttons = tester.getBottomLeft(
          find.byTooltip('Customize dashboard'),
        );
        expect(
          tester.getTopLeft(find.byType(MissedWorkoutCard)).dy,
          greaterThanOrEqualTo(buttons.dy - 8),
        );
      });
    });
  }

  testWidgets('a workout finished 2 minutes after the last sync shows on '
      'resume', (tester) async {
    await runHome(tester, HxDesign.sage, (container) async {
      container.read(healthAutoSyncProvider);
      await settle(tester);
      expect(
        container.read(lastHealthSyncTimestampProvider),
        DateTime(2026, 12, 7, 18),
      );
      expect(find.text(_title), findsNothing);

      health.workouts = [_lift(DateTime(2026, 12, 7, 17, 20))];
      clock.set(DateTime(2026, 12, 7, 18, 3));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settle(tester);

      expect(find.text(_title), findsOneWidget);
      // The full sync keeps its 15-minute limit.
      expect(
        container.read(lastHealthSyncTimestampProvider),
        DateTime(2026, 12, 7, 18),
      );
    });
  });
}
