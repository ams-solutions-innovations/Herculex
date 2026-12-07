import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/app/router/router.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/features/auth/application/account_session_coordinator.dart';
import 'package:herculex/features/auth/application/account_session_providers.dart';
import 'package:herculex/features/auth/data/auth_repository.dart';
import 'package:herculex/features/auth/data/local_auth_repository.dart';
import 'package:herculex/features/auth/data/supabase_auth_service.dart';
import 'package:herculex/features/auth/domain/auth_session.dart';
import 'package:herculex/features/auth/presentation/account_sign_in_view.dart';
import 'package:herculex/features/auth/presentation/widgets/auth_password_recovery_listener.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'fake_auth_provider_service.dart';

const _session = AuthSession(
  uid: 'user-1',
  email: 'athlete@herculex.app',
  displayName: 'Athlete',
  provider: AuthProvider.emailPassword,
  idToken: 'token',
  isEmailVerified: true,
);

// Not const: Supabase makes a new object per event, and "reported once" is
// about that object.
AuthState _event(AuthChangeEvent event) => AuthState(event, null);

Future<int> _count(Stream<AuthState> source) =>
    SupabaseAuthService.recoveriesFrom(source).length;

String _path(GoRouter router) =>
    router.routerDelegate.currentConfiguration.uri.path;

Future<(FakeAuthProviderService, GoRouter, ProviderContainer)> _app(
  WidgetTester tester, {
  required List<RouteBase> routes,
  List<Override> overrides = const [],
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final service = FakeAuthProviderService();
  addTearDown(service.dispose);
  final router = GoRouter(routes: routes);
  addTearDown(router.dispose);
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      authServiceProvider.overrideWithValue(service),
      routerProvider.overrideWithValue(router),
      ...overrides,
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        theme: AppTheme.lightTheme,
        routerConfig: router,
        builder: (context, child) =>
            AuthPasswordRecoveryListener(child: child!),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (service, router, container);
}

GoRoute _page(String path, [String label = '']) => GoRoute(
  path: path,
  builder: (_, _) => Scaffold(body: Text(label)),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('which auth events are a password recovery', () {
    test('a passwordRecovery event is a recovery', () async {
      final source = Stream.value(_event(AuthChangeEvent.passwordRecovery));
      expect(await _count(source), 1);
    });

    test('sign-in, token refresh and sign-out are not recoveries', () async {
      final source = Stream.fromIterable([
        _event(AuthChangeEvent.signedIn),
        _event(AuthChangeEvent.tokenRefreshed),
        _event(AuthChangeEvent.signedOut),
      ]);
      expect(await _count(source), 0);
    });

    // Supabase replays its auth history to every new listener, and the app
    // listens again whenever an account wipe rebuilds the providers.
    test('the same recovery is reported once', () async {
      final replayed = _event(AuthChangeEvent.passwordRecovery);
      expect(await _count(Stream.value(replayed)), 1);
      expect(await _count(Stream.value(replayed)), 0);
    });

    test('errors on the auth stream are ignored', () async {
      final source = Stream<AuthState>.multi((c) {
        c.addError(const AuthException('offline'));
        c.add(_event(AuthChangeEvent.passwordRecovery));
        c.close();
      });
      expect(await _count(source), 1);
    });

    test(
      'a recovery link without a verifier is a link failure, not a recovery',
      () async {
        const noVerifier = AuthException(
          'Code verifier could not be found in local storage.',
        );
        expect(SupabaseAuthService.isLinkFailure(noVerifier), isTrue);
        expect(await _count(Stream<AuthState>.error(noVerifier)), 0);
      },
    );
  });

  test(
    'a recovery before anyone listened reaches the first listener',
    () async {
      SharedPreferences.setMockInitialValues({});
      final local = LocalAuthRepository(await SharedPreferences.getInstance());
      final service = FakeAuthProviderService();
      final repo = AuthRepository(localRepository: local, authService: service);
      addTearDown(() async {
        repo.dispose();
        local.dispose();
        await service.dispose();
      });

      service.emitRecovery();
      await pumpEventQueue();

      var first = 0;
      var later = 0;
      final a = repo.passwordRecoveries().listen((_) => first++);
      await pumpEventQueue();
      final b = repo.passwordRecoveries().listen((_) => later++);
      await pumpEventQueue();
      expect([first, later], [1, 0]);

      service.emitRecovery();
      await pumpEventQueue();
      expect([first, later], [2, 1]);
      await a.cancel();
      await b.cancel();
    },
  );

  testWidgets('a recovery opens the reset-password screen', (tester) async {
    final (service, router, _) = await _app(
      tester,
      routes: [_page('/'), _page(AppRoutes.resetPassword, 'new password')],
    );

    service.emitRecovery();
    await tester.pumpAndSettle();

    expect(_path(router), AppRoutes.resetPassword);
    expect(find.text('new password'), findsOneWidget);
  });

  testWidgets('the sign-in page behind it does not move on into the app', (
    tester,
  ) async {
    final phase = StateProvider((_) => AccountPhase.signedOut);
    final (service, router, container) = await _app(
      tester,
      overrides: [accountPhaseProvider.overrideWith((ref) => ref.watch(phase))],
      routes: [
        _page('/'),
        GoRoute(
          path: AppRoutes.accountSignIn,
          builder: (_, _) => const AccountSignInView(),
        ),
        _page(AppRoutes.resetPassword, 'new password'),
        _page(AppRoutes.app, 'the app'),
      ],
    );
    unawaited(router.push(AppRoutes.accountSignIn));
    await tester.pumpAndSettle();

    // The link signs in, and the phone starts claiming its data.
    container.read(phase.notifier).state = AccountPhase.claiming;
    service.emit(_session);
    service.emitRecovery();
    await tester.pump();
    await tester.pump();
    // Claimed while the sign-in page is still sliding away.
    container.read(phase.notifier).state = AccountPhase.ready;
    await tester.pumpAndSettle();

    expect(_path(router), AppRoutes.resetPassword);
    expect(find.text('the app'), findsNothing);
    await tester.pump(const Duration(seconds: 12));
  });
}
