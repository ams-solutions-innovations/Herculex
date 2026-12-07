import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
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
      'Notifications',
      'Preferences',
      'Data & Library',
      'Account',
      'About & Attribution',
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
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

  testWidgets('the profile ends with the account and a way to sign out', (
    tester,
  ) async {
    final container = await pump(
      tester,
      const ProfileView(),
      profile: _profile,
      session: _session,
    );

    expect(find.text('Switch account'), findsOneWidget);
    expect(find.text('Sign out'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump();
  });

  testWidgets(
    'ProfileView renders sex picker, appearance, notifications, data and library',
    (tester) async {
      final profileContainer = await pump(
        tester,
        const ProfileView(),
        profile: _profile,
      );

      // Biological sex row opens a bottom sheet
      expect(find.text('Biological sex'), findsOneWidget);
      await tester.tap(find.text('Biological sex'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ListTile, 'Male'), findsOneWidget);
      expect(find.widgetWithText(ListTile, 'Female'), findsOneWidget);

      // Select Male to close the sheet
      await tester.tap(find.widgetWithText(ListTile, 'Male'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ListTile, 'Female'), findsNothing);

      // App Appearance section
      expect(find.text('App Appearance'), findsOneWidget);
      expect(find.text('Theme'), findsOneWidget);
      expect(find.text('App Colors'), findsOneWidget);
      expect(find.text('Units'), findsOneWidget);
      expect(find.text('Widget Theme'), findsOneWidget);
      expect(find.text('Transparency'), findsOneWidget);
      expect(find.text('Widget shape'), findsOneWidget);

      // Notifications section (Notification Theme appears in both App Appearance & Notifications)
      expect(find.text('Notification Theme'), findsNWidgets(2));
      expect(find.text('Notifications'), findsWidgets);

      // Your Data section
      expect(find.text('Your Data'), findsOneWidget);
      for (final label in const [
        'Insights',
        'Body Measurements',
        'Cloud sync',
        // Tests run as an Android phone. Apple Health / Health Connect used
        // to be reachable only from Settings → Permissions.
        'Health Connect',
        'Export Data (JSON)',
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }

      // Library section
      expect(find.text('Library'), findsOneWidget);
      for (final label in const [
        'My Gyms',
        'Micro Workouts',
        'Exercise Library',
        'Custom Foods',
        'Custom Recipes',
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      profileContainer.dispose();
      await tester.pump();
    },
  );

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
      // Tests run as an Android phone: the Health apps tile.
      'Health Connect',
      'My Gyms',
      'Micro Workouts',
      'Exercise Library',
      'Custom Foods',
      'Custom Recipes',
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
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
