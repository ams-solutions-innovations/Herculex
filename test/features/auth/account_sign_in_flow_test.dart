import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/data/sync/sync_service.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/features/auth/domain/auth_session.dart';
import 'package:herculex/features/auth/presentation/account_sign_in_view.dart';
import 'package:herculex/features/profile/presentation/widgets/profile_account_card.dart';
import 'package:herculex/features/settings/presentation/account_settings_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../auth/fake_auth_provider_service.dart';
import '../../sync/fake_sync_backend_service.dart';

const _home = 'HOME';

const _session = AuthSession(
  uid: 'u1',
  provider: AuthProvider.emailPassword,
  email: 'me@example.com',
  isEmailVerified: true,
);

/// Mounts the account screens behind a router the way the app does: the
/// tab shell at [AppRoutes.app], with [start] pushed on top of it.
Future<FakeAuthProviderService> _pump(
  WidgetTester tester, {
  AuthSession? session,
  String start = AppRoutes.settingsAccount,
}) async {
  tester.view.devicePixelRatio = 3;
  tester.view.physicalSize = const Size(393, 852) * 3;
  addTearDown(tester.view.reset);

  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final service = FakeAuthProviderService()..current = session;
  addTearDown(service.dispose);
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  addTearDown(db.close);
  final sync = SyncService(db: db, backend: FakeSyncBackendService());
  addTearDown(sync.dispose);

  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      authServiceProvider.overrideWithValue(service),
      syncServiceProvider.overrideWithValue(sync),
      syncStateProvider.overrideWith(
        (ref) => Stream.value(const SyncState(phase: SyncPhase.disabled)),
      ),
    ],
  );
  addTearDown(container.dispose);
  // What app start does: the stored session reaches the local cache that
  // authSessionProvider reads.
  await container.read(authRepositoryProvider).hydrate();

  final router = GoRouter(
    initialLocation: AppRoutes.app,
    routes: [
      GoRoute(
        path: AppRoutes.app,
        builder: (_, _) => const Scaffold(
          body: Column(children: [Text(_home), ProfileAccountCard()]),
        ),
      ),
      GoRoute(
        path: AppRoutes.settingsAccount,
        builder: (_, _) => const AccountSettingsView(),
      ),
      GoRoute(path: AppRoutes.accountSignIn, builder: accountSignInRoute),
    ],
  );
  addTearDown(router.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        theme: AppTheme.darkTheme,
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
  if (start != AppRoutes.app) {
    router.push(start);
    await tester.pumpAndSettle();
  }
  return service;
}

/// Taps [label] on the confirmation dialog.
Future<void> _confirm(WidgetTester tester, String label) async {
  await tester.tap(
    find.descendant(of: find.byType(AlertDialog), matching: find.text(label)),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('Account screen', () {
    testWidgets('signed out, it offers an account, not "Supabase", and opens '
        'a full sign-in page rather than a sheet', (tester) async {
      await _pump(tester);

      expect(find.textContaining('Supabase'), findsNothing);
      await tester.tap(find.text('Sign in or create an account'));
      await tester.pumpAndSettle();

      expect(find.byType(BottomSheet), findsNothing);
      expect(find.byType(AccountSignInView), findsOneWidget);
      expect(find.text('Continue with Apple'), findsOneWidget);
      // Opened from Settings there is a way back, not a way around.
      expect(find.text('Continue without an account'), findsNothing);
      expect(find.byTooltip('Back'), findsOneWidget);
    });

    testWidgets('signing in from that page returns to the account screen, '
        'now signed in', (tester) async {
      await _pump(tester);
      await tester.tap(find.text('Sign in or create an account'));
      await tester.pumpAndSettle();

      await tester.tap(find.textContaining('Already have an account?'));
      await tester.pumpAndSettle();
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'athlete@example.com');
      await tester.enterText(fields.at(1), 'long-enough-password');
      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();

      expect(find.byType(AccountSignInView), findsNothing);
      expect(find.byType(AccountSettingsView), findsOneWidget);
      expect(find.text('Sign Out'), findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('signing out lands on the sign-in page, which can still '
        'take you back in without an account', (tester) async {
      final service = await _pump(tester, session: _session);

      await tester.tap(find.text('Sign Out'));
      await tester.pumpAndSettle();
      await _confirm(tester, 'Sign out');

      expect(service.signOutCalls, 1);
      expect(find.byType(AccountSignInView), findsOneWidget);
      expect(find.text('Continue with Apple'), findsOneWidget);
      // Signed out, there is nothing to go back to.
      expect(find.byTooltip('Back'), findsNothing);

      await tester.tap(find.text('Continue without an account'));
      await tester.pumpAndSettle();
      expect(find.text(_home), findsOneWidget);
    });
  });

  group('Profile account card', () {
    testWidgets('signed in, it shows the account with Switch account and '
        'Sign out', (tester) async {
      await _pump(tester, session: _session, start: AppRoutes.app);

      expect(find.text('me@example.com'), findsOneWidget);
      expect(find.text('Switch account'), findsOneWidget);
      expect(find.text('Sign out'), findsOneWidget);
    });

    testWidgets('Switch account signs out and opens the sign-in page', (
      tester,
    ) async {
      final service = await _pump(
        tester,
        session: _session,
        start: AppRoutes.app,
      );

      await tester.tap(find.text('Switch account'));
      await tester.pumpAndSettle();
      await _confirm(tester, 'Switch account');

      expect(service.signOutCalls, 1);
      expect(find.byType(AccountSignInView), findsOneWidget);
    });

    testWidgets('signed out, it offers to sign in', (tester) async {
      await _pump(tester, start: AppRoutes.app);

      expect(find.text('Switch account'), findsNothing);
      await tester.tap(find.text('Sign in or create an account'));
      await tester.pumpAndSettle();
      expect(find.byType(AccountSignInView), findsOneWidget);
    });
  });
}
