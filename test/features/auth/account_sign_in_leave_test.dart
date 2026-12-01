import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/features/auth/application/account_session_coordinator.dart';
import 'package:herculex/features/auth/application/account_session_providers.dart';
import 'package:herculex/features/auth/domain/auth_session.dart';
import 'package:herculex/features/auth/presentation/account_sign_in_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../auth/fake_auth_provider_service.dart';

const _home = 'HOME';

const _session = AuthSession(
  uid: 'user-b',
  provider: AuthProvider.emailPassword,
  email: 'b@example.com',
  isEmailVerified: true,
);

final _phase = StateProvider<AccountPhase>((ref) => AccountPhase.signedOut);

/// The sign-in page used to go to the app the instant a session existed. A
/// session of a *different* account is, at that instant, still sitting on the
/// previous account's data: the page now waits for the claim to finish.
void main() {
  late StreamController<AuthSession?> auth;

  Future<ProviderContainer> pump(WidgetTester tester) async {
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(393, 852) * 3;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    auth = StreamController<AuthSession?>.broadcast();
    addTearDown(auth.close);
    final service = FakeAuthProviderService();
    addTearDown(service.dispose);

    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        authServiceProvider.overrideWithValue(service),
        authSessionProvider.overrideWith((ref) => auth.stream),
        accountPhaseProvider.overrideWith((ref) => ref.watch(_phase)),
      ],
    );
    addTearDown(container.dispose);

    final router = GoRouter(
      initialLocation: AppPaths.accountSignIn(signedOut: true),
      routes: [
        GoRoute(
          path: AppRoutes.app,
          builder: (_, _) => const Scaffold(body: Text(_home)),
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
    return container;
  }

  testWidgets('a session still being claimed does not leave the page', (
    tester,
  ) async {
    final container = await pump(tester);

    container.read(_phase.notifier).state = AccountPhase.claiming;
    auth.add(_session);
    await tester.pumpAndSettle();

    expect(find.byType(AccountSignInView), findsOneWidget);
    expect(find.text(_home), findsNothing);
  });

  testWidgets('it leaves once the claim is done', (tester) async {
    final container = await pump(tester);
    container.read(_phase.notifier).state = AccountPhase.claiming;
    auth.add(_session);
    await tester.pumpAndSettle();

    container.read(_phase.notifier).state = AccountPhase.ready;
    await tester.pumpAndSettle();

    expect(find.text(_home), findsOneWidget);
    expect(find.byType(AccountSignInView), findsNothing);
  });

  testWidgets('and goes on to the restoring screen, if that is the phase', (
    tester,
  ) async {
    final container = await pump(tester);
    container.read(_phase.notifier).state = AccountPhase.claiming;
    auth.add(_session);
    await tester.pumpAndSettle();

    container.read(_phase.notifier).state = AccountPhase.restoring;
    await tester.pumpAndSettle();

    // The router (not under test here) turns "go to the app" into the
    // restoring screen; the page itself must simply not wait any longer.
    expect(find.byType(AccountSignInView), findsNothing);
  });

  testWidgets('with no claim to wait for it leaves at once', (tester) async {
    await pump(tester);

    auth.add(_session);
    await tester.pumpAndSettle();

    expect(find.text(_home), findsOneWidget);
  });
}
