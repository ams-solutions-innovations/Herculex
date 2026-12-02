import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/notifications/in_app_notification_controller.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/features/auth/data/auth_repository.dart';
import 'package:herculex/features/auth/data/local_auth_repository.dart';
import 'package:herculex/features/auth/data/supabase_auth_service.dart';
import 'package:herculex/features/auth/domain/auth_outcomes.dart';
import 'package:herculex/features/auth/presentation/widgets/auth_link_failure_listener.dart';
import 'package:herculex/features/onboarding/presentation/views/onboarding_view.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'fake_auth_provider_service.dart';

const _notice =
    'That link has expired or was opened on another device. Sign in with '
    'your email and password.';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('which Supabase errors are a failed emailed link', () {
    final failures = <String, AuthException>{
      'an expired link, as Supabase redirects it': const AuthException(
        'Email link is invalid or has expired',
        statusCode: 'otp_expired',
        code: 'access_denied',
      ),
      'a link opened on a phone that never started sign-up':
          const AuthException(
            'Code verifier could not be found in local storage.',
          ),
      'a link with no code in it': const AuthPKCEGrantCodeExchangeError(
        'No code detected in query parameters.',
      ),
      'a verifier replaced by a later sign-up': const AuthApiException(
        'code challenge does not match previously saved code verifier',
        statusCode: '400',
        code: 'bad_code_verifier',
      ),
      'a flow the server no longer knows': const AuthApiException(
        'invalid flow state, no valid flow state found',
        statusCode: '404',
        code: 'flow_state_not_found',
      ),
      'a flow that timed out': const AuthApiException(
        'invalid flow state, flow state has expired',
        statusCode: '403',
        code: 'flow_state_expired',
      ),
    };
    for (final MapEntry(key: name, value: error) in failures.entries) {
      test(
        name,
        () => expect(SupabaseAuthService.isLinkFailure(error), isTrue),
      );
    }

    final others = <String, Object>{
      'offline during a token refresh': AuthRetryableFetchException(),
      'a revoked session': const AuthApiException(
        'Invalid Refresh Token',
        statusCode: '400',
        code: 'refresh_token_not_found',
      ),
      'a cancelled web sign-in': const AuthException(
        'The user denied access',
        code: 'access_denied',
      ),
      'anything that is not an auth error': StateError('boom'),
    };
    for (final MapEntry(key: name, value: error) in others.entries) {
      test(
        'not $name',
        () => expect(SupabaseAuthService.isLinkFailure(error), isFalse),
      );
    }
  });

  // Supabase replays its whole auth history, errors included, to every new
  // listener, and the app listens again whenever an account wipe rebuilds the
  // providers.
  test('a replayed link failure is reported once', () async {
    const expired = AuthPKCEGrantCodeExchangeError('expired');
    final other = StateError('offline');
    Stream<int> history() => Stream.multi((c) {
      c.addError(expired);
      c.addError(other);
      c.add(1);
      c.close();
    });

    Future<List<Object>> listen() async {
      final seen = <Object>[];
      await SupabaseAuthService.reportLinkFailures(
        history(),
      ).handleError((Object e) => seen.add(e)).forEach(seen.add);
      return seen;
    }

    expect(await listen(), [isA<AuthLinkFailure>(), same(other), 1]);
    expect(await listen(), [same(other), 1]);
  });

  test(
    'a link that failed before any screen listened is kept until one does',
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

      service.emitError(AuthLinkFailure());
      await pumpEventQueue();

      final first = <AuthLinkFailure>[];
      final sub = repo.linkFailures().listen(first.add);
      await pumpEventQueue();
      expect(first, hasLength(1));

      service.emitError(AuthLinkFailure());
      await pumpEventQueue();
      expect(first, hasLength(2));
      await sub.cancel();

      final later = <AuthLinkFailure>[];
      final sub2 = repo.linkFailures().listen(later.add);
      await pumpEventQueue();
      expect(later, isEmpty, reason: 'already shown');
      await sub2.cancel();
    },
  );

  testWidgets('the link that launched the app is reported once it is up', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final service = FakeAuthProviderService();
    addTearDown(service.dispose);
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        authServiceProvider.overrideWithValue(service),
      ],
    );
    addTearDown(container.dispose);
    // Startup builds the repository before the first frame; the link fails in
    // between.
    container.read(authRepositoryProvider);
    service.emitError(AuthLinkFailure());
    await tester.pump();

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: AuthLinkFailureListener(child: SizedBox()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(
      container.read(inAppNotificationControllerProvider).current?.value,
      _notice,
    );
    await tester.pump(const Duration(seconds: 12));
  });

  testWidgets('a failed link shows a notice and keeps the form', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(393, 852) * 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final service = FakeAuthProviderService();
    addTearDown(service.dispose);
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        authServiceProvider.overrideWithValue(service),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          builder: (context, child) => AuthLinkFailureListener(child: child!),
          home: const OnboardingView(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign up with email'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'a@example.com');

    service.emitError(AuthLinkFailure());
    await tester.pump();
    await tester.pump();

    final notice = container.read(inAppNotificationControllerProvider).current!;
    expect(notice.value, _notice);
    expect(find.text('a@example.com'), findsOneWidget);
    expect(find.byType(TextField), findsWidgets);
    await tester.pump(const Duration(seconds: 12));
  });
}
