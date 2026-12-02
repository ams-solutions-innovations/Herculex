import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/features/auth/application/account_session_coordinator.dart';
import 'package:herculex/features/auth/application/account_session_providers.dart';
import 'package:herculex/features/dashboard/domain/dashboard_config.dart';
import 'package:herculex/features/dashboard/presentation/dashboard_view.dart';
import 'package:herculex/features/nutrition/presentation/views/activity_calibration_view.dart';
import 'package:herculex/features/nutrition/presentation/views/goals_view.dart';
import 'package:herculex/features/nutrition/presentation/views/nutrition_targets_view.dart';
import 'package:herculex/features/profile/domain/profile.dart';
import 'package:herculex/features/profile/presentation/profile_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// In ghost mode the screens that are built from the profile (BMI, body fat,
/// TDEE, targets) say "connect to load your account" instead of showing
/// defaults, and the profile tab offers no form: saving one would overwrite
/// the profile the account already has in the cloud.
void main() {
  Future<void> pumpGhost(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          accountPhaseProvider.overrideWith((ref) => AccountPhase.ghost),
          // The profile stream is what a ghost-mode phone really has: nothing.
          profileProvider.overrideWith((ref) => Stream<Profile?>.value(null)),
        ],
        child: MaterialApp(theme: AppTheme.darkTheme, home: screen),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  final screens = <String, Widget>{
    'the profile tab': const ProfileView(),
    'goals': const GoalsView(),
    'nutrition targets': const NutritionTargetsView(),
    'calibration': const ActivityCalibrationView(),
  };

  for (final entry in screens.entries) {
    testWidgets('${entry.key} shows the connect state', (tester) async {
      await pumpGhost(tester, entry.value);

      expect(find.text('Connect to load your account'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
    });
  }

  testWidgets('the profile tab offers no form to save a new profile', (
    tester,
  ) async {
    await pumpGhost(tester, const ProfileView());

    expect(find.byType(TextField), findsNothing);
    expect(find.textContaining('Save'), findsNothing);
  });

  test('the dashboard cards built from targets are the guarded ones', () {
    expect(
      DashboardWidgetType.values.where(dashboardWidgetNeedsAccountStats),
      unorderedEquals([
        DashboardWidgetType.macros,
        DashboardWidgetType.remainingCalories,
        DashboardWidgetType.calorieTrends,
        DashboardWidgetType.bodyweightTrends,
      ]),
    );
  });

  for (final (phase, expectsProfile) in [
    (AccountPhase.ghost, false),
    (AccountPhase.claiming, false),
    (AccountPhase.restoring, false),
    (AccountPhase.failed, false),
    (AccountPhase.ready, true),
    (AccountPhase.signedOut, true),
  ]) {
    test(
      'a weigh-in in $phase ${expectsProfile ? "creates" : "does not create"} '
      'a profile',
      () async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final db = AppDatabase.forTesting(NativeDatabase.memory());
        final container = ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            appDatabaseProvider.overrideWithValue(db),
            accountPhaseProvider.overrideWith((ref) => phase),
          ],
        );
        addTearDown(() async {
          container.dispose();
          await db.close();
        });

        await container
            .read(measurementsRepositoryProvider)
            .logMeasurement(
              dateIso: '2026-12-02',
              metric: 'bodyweight',
              value: 70,
            );

        expect(
          container.read(localProfileRepositoryProvider).currentProfile != null,
          expectsProfile,
        );
      },
    );
  }
}
