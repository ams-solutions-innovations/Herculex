import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/data/sync/sync_service.dart';
import 'package:herculex/features/auth/domain/auth_session.dart';
import 'package:herculex/features/gamification/application/gamification_providers.dart';
import 'package:herculex/features/measurements/data/measurements_repository.dart';
import 'package:herculex/features/notifications/presentation/notification_settings_view.dart';
import 'package:herculex/features/nutrition/application/nutrition_providers.dart';
import 'package:herculex/features/nutrition/application/tdee_providers.dart';
import 'package:herculex/features/physique/application/physique_providers.dart';
import 'package:herculex/features/profile/domain/profile.dart';
import 'package:herculex/features/profile/presentation/profile_view.dart';
import 'package:herculex/features/settings/presentation/account_settings_view.dart';
import 'package:herculex/features/settings/presentation/appearance_settings_view.dart';
import 'package:herculex/features/settings/presentation/data_library_settings_view.dart';
import 'package:herculex/features/settings/presentation/permissions_settings_view.dart';
import 'package:herculex/features/settings/presentation/preferences_settings_view.dart';
import 'package:herculex/features/settings/presentation/settings_view.dart';
import 'package:herculex/features/settings/presentation/widgets/appearance_toggles.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/go_router_test_harness.dart';

class _FakeMeasurementsRepository extends Fake
    implements MeasurementsRepository {
  @override
  Stream<List<BodyMeasurementData>> watchAll() => Stream.value(const []);

  @override
  Future<void> syncOnStartup() async {}
}

const _profile = Profile(
  goal: FitnessGoal.maintenance,
  activityLevel: ActivityLevel.lightlyActive,
);

const _session = AuthSession(
  uid: 'u1',
  provider: AuthProvider.emailPassword,
  email: 'me@example.com',
  isEmailVerified: true,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<ProviderContainer> pump(
    WidgetTester tester,
    Widget view, {
    AuthSession? session,
    Profile? profile,
    PlatformCapabilities? platform,
  }) async {
    tester.view.physicalSize = const Size(1080, 4800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        authSessionProvider.overrideWith((ref) => Stream.value(session)),
        syncStateProvider.overrideWith(
          (ref) => Stream.value(const SyncState(phase: SyncPhase.disabled)),
        ),
        measurementsRepositoryProvider.overrideWithValue(
          _FakeMeasurementsRepository(),
        ),
        activePhysiqueGoalProvider.overrideWith((ref) => Stream.value(null)),
        dreamPhysiqueSummaryProvider.overrideWith((ref) => Stream.value(null)),
        latestTdeeEstimateProvider.overrideWith((ref) => Stream.value(null)),
        levelProgressProvider.overrideWith((ref) => const Stream.empty()),
        funFactProvider.overrideWith((ref) async => null),
        effectiveTargetsProvider.overrideWith((ref, _) async => null),
        if (platform != null)
          platformCapabilitiesProvider.overrideWithValue(platform),
      ],
    );
    addTearDown(container.dispose);
    if (profile != null) {
      await container.read(localProfileRepositoryProvider).save(profile);
    }

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(home: view),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets('hub lists every category and About', (tester) async {
    await pump(tester, const SettingsView());

    for (final label in const [
      'Appearance',
      'Permissions',
      // Tests run as an Android phone.
      'Health',
      'Notifications',
      'Preferences',
      'Data & Library',
      'Account',
      'About & Attribution',
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
  });

  testWidgets('Health sits after Permissions and names its store', (
    tester,
  ) async {
    await pump(tester, const SettingsView());

    final permissions = tester.getTopLeft(find.text('Permissions')).dy;
    final health = tester.getTopLeft(find.text('Health')).dy;
    final notifications = tester.getTopLeft(find.text('Notifications')).dy;
    expect(health, greaterThan(permissions));
    expect(health, lessThan(notifications));
    expect(find.textContaining('Health Connect'), findsOneWidget);
  });

  testWidgets('the web hub has no Health row', (tester) async {
    await pump(
      tester,
      const SettingsView(),
      platform: const PlatformCapabilities.web(),
    );

    expect(find.text('Health'), findsNothing);
  });

  testWidgets('My watch is offered where an Apple Watch can be paired', (
    tester,
  ) async {
    await pump(
      tester,
      const SettingsView(),
      platform: const PlatformCapabilities(
        isWeb: false,
        platform: TargetPlatform.iOS,
      ),
    );

    expect(find.text('My watch'), findsOneWidget);
  });

  testWidgets('Android has no My watch row', (tester) async {
    await pump(
      tester,
      const SettingsView(),
      platform: const PlatformCapabilities(
        isWeb: false,
        platform: TargetPlatform.android,
      ),
    );

    expect(find.text('My watch'), findsNothing);
  });

  testWidgets('hub shows the signed-in email under Account', (tester) async {
    await pump(tester, const SettingsView(), session: _session);
    expect(find.text('me@example.com'), findsOneWidget);
  });

  testWidgets('Appearance holds theme, colors and units', (tester) async {
    await pump(tester, const AppearanceSettingsView());

    expect(find.text('Theme'), findsOneWidget);
    expect(find.text('App Colors'), findsOneWidget);
    expect(find.text('Notification Theme'), findsOneWidget);
    expect(find.text('Units'), findsWidgets);
    expect(find.text('Metric'), findsOneWidget);
    expect(find.text('Widget Theme'), findsOneWidget);
    expect(find.text('Transparency'), findsOneWidget);
    expect(find.text('Widget shape'), findsOneWidget);
  });

  testWidgets('NotificationSettingsView renders Notification Theme toggle', (
    tester,
  ) async {
    await pump(tester, const NotificationSettingsView());

    expect(find.text('Notification Theme'), findsOneWidget);
    expect(find.byType(NotificationStyleToggle), findsOneWidget);
  });

  testWidgets('the profile scrolls under the home indicator instead of '
      'stopping in a strip above it', (tester) async {
    tester.view.padding = const FakeViewPadding(bottom: 34);
    addTearDown(tester.view.resetPadding);
    final container = await pump(
      tester,
      const ProfileView(),
      profile: _profile,
    );

    final screenBottom =
        tester.view.physicalSize.height / tester.view.devicePixelRatio;
    expect(tester.getRect(find.byType(ListView).first).bottom, screenBottom);

    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump();
  });

  testWidgets('the profile is only the profile', (tester) async {
    final profileContainer = await pump(
      tester,
      const ProfileView(),
      profile: _profile,
      session: _session,
    );

    for (final label in const ['Body Stats', 'Activity Level']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }

    // Biological sex row opens a bottom sheet
    expect(find.text('Biological sex'), findsOneWidget);
    await tester.tap(find.text('Biological sex'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, 'Male'), findsOneWidget);
    await tester.tap(find.widgetWithText(ListTile, 'Male'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, 'Female'), findsNothing);

    // Everything else lives in Settings now.
    for (final label in const [
      'App Appearance',
      'Widget Theme',
      'Notification Theme',
      'Your Data',
      'Export Data (JSON)',
      'Library',
      'Exercise Library',
      'Gym Buddy & Friends',
      'Switch account',
      'Sign out',
    ]) {
      expect(find.text(label), findsNothing, reason: label);
    }

    await tester.pumpWidget(const SizedBox.shrink());
    profileContainer.dispose();
    await tester.pump();
  });

  testWidgets('the gear on the profile opens Settings', (tester) async {
    final container = await pump(tester, const SizedBox(), profile: _profile);
    final harness = GoRouterTestHarness(
      home: (_) => const ProfileView(),
      stubRoutes: {
        AppRoutes.settings: (_, _) =>
            const StubRouteScreen(label: 'Settings hub'),
      },
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: harness.app),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Settings hub'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump();
  });

  testWidgets('Permissions holds media, system settings and health', (
    tester,
  ) async {
    await pump(tester, const PermissionsSettingsView());

    expect(find.text('Media Controls Permission'), findsOneWidget);
    expect(find.text('System app settings'), findsOneWidget);
    expect(find.text('Health Integrations'), findsOneWidget);
  });

  testWidgets('Data & Library holds sync, export and the libraries', (
    tester,
  ) async {
    await pump(tester, const DataLibrarySettingsView());

    for (final label in const [
      'Cloud sync',
      'Export Data (JSON)',
      'Insights',
      'Body Measurements',
      'Weekly reports',
      'Import workouts',
      'My Gyms',
      'Micro Workouts',
      'Exercise Library',
      'Custom Foods',
      'Custom Recipes',
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    // Health has its own row on the settings hub.
    expect(find.textContaining('Health Connect'), findsNothing);
  });

  group('Account', () {
    testWidgets('signed out offers sign-in, no account deletion', (
      tester,
    ) async {
      await pump(tester, const AccountSettingsView());

      expect(find.text('Sign in or create an account'), findsOneWidget);
      expect(find.text('Sign Out'), findsNothing);
      expect(find.text('Delete Account'), findsNothing);
      expect(find.text('Clear All Data'), findsOneWidget);
    });

    testWidgets('signed in offers sign-out and account deletion', (
      tester,
    ) async {
      await pump(tester, const AccountSettingsView(), session: _session);

      expect(find.text('me@example.com'), findsOneWidget);
      expect(find.text('Sign Out'), findsOneWidget);
      expect(find.text('Delete Account'), findsOneWidget);
      expect(find.text('Clear All Data'), findsOneWidget);
    });

    testWidgets('signed in offers Switch account', (tester) async {
      await pump(tester, const AccountSettingsView(), session: _session);
      expect(find.text('Switch account'), findsOneWidget);
    });

    testWidgets('signed out has no Switch account', (tester) async {
      await pump(tester, const AccountSettingsView());
      expect(find.text('Switch account'), findsNothing);
    });

    testWidgets('a long email stays whole on one line on a phone', (
      tester,
    ) async {
      // It used to wrap mid-address: "…@gmail.c" / "om".
      const email = 'aleksandar.bojic2799@gmail.com';
      await pump(
        tester,
        const AccountSettingsView(),
        session: const AuthSession(
          uid: 'u1',
          provider: AuthProvider.emailPassword,
          email: email,
          isEmailVerified: true,
        ),
      );
      tester.view.physicalSize = const Size(360, 1600);
      await tester.pumpAndSettle();

      final paragraph = tester.renderObject<RenderParagraph>(find.text(email));
      final oneLine = paragraph.getFullHeightForCaret(
        const TextPosition(offset: 0),
      );
      expect(paragraph.size.height, closeTo(oneLine, 1));
      expect(paragraph.didExceedMaxLines, isFalse);
      // Whole, and clear of the status pill beside it.
      expect(
        tester.getRect(find.text(email)).right,
        lessThanOrEqualTo(tester.getRect(find.text('Online')).left),
      );
    });
  });

  group('Preferences', () {
    testWidgets('burned-calories switch writes to the stored profile', (
      tester,
    ) async {
      final container = await pump(
        tester,
        const PreferencesSettingsView(),
        profile: _profile,
      );

      final tile = find.ancestor(
        of: find.text('Include Burned Calories'),
        matching: find.byType(Row),
      );
      await tester.tap(
        find.descendant(of: tile.first, matching: find.byType(Switch)),
      );
      await tester.pumpAndSettle();

      // The write completed above. Reading the saved value avoids waiting for
      // a newly subscribed microtask stream inside the widget test's fake clock.
      final saved = container
          .read(localProfileRepositoryProvider)
          .currentProfile;
      expect(saved?.countBurnedCalories, isTrue);
      // The other Profile fields survive the write.
      expect(saved?.goal, FitnessGoal.maintenance);
    });

    testWidgets('Honest Hercul needs the 18+ confirmation', (tester) async {
      final container = await pump(
        tester,
        const PreferencesSettingsView(),
        profile: _profile,
      );

      final tile = find.ancestor(
        of: find.text('Honest Hercul (18+)'),
        matching: find.byType(Row),
      );
      await tester.tap(
        find.descendant(of: tile.first, matching: find.byType(Switch)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Enable Honest Hercul?'), findsOneWidget);
      var saved = container.read(localProfileRepositoryProvider).currentProfile;
      expect(saved?.herculTone, 'normal');

      await tester.tap(find.text('Yes, I am 18+'));
      await tester.pumpAndSettle();

      saved = container.read(localProfileRepositoryProvider).currentProfile;
      expect(saved?.herculTone, 'honest');
    });
  });
}
