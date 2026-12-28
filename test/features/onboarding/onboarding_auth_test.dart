import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/notifications/in_app_notification_controller.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/features/auth/domain/auth_outcomes.dart';
import 'package:herculex/features/auth/domain/auth_session.dart';
import 'package:herculex/features/onboarding/presentation/views/onboarding_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../auth/fake_auth_provider_service.dart';

const _introHeadline = 'Every set, logged in seconds.';

/// iPhone 15 in points, and the height of its keyboard with the
/// suggestion bar.
const _iphone = Size(393, 852);
const _keyboard = 336.0;

/// The home-indicator inset at the bottom of the same phone.
const _homeIndicator = 34.0;

Future<(FakeAuthProviderService, ProviderContainer)> _pump(
  WidgetTester tester, {
  Object? throwOnRegister,
  Size screen = const Size(450, 900),
}) async {
  tester.view.devicePixelRatio = 3;
  tester.view.physicalSize = screen * 3;
  addTearDown(tester.view.reset);

  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final service = FakeAuthProviderService(throwOnRegister: throwOnRegister);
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
        home: const OnboardingView(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (service, container);
}

Future<void> _openEmailForm(WidgetTester tester) async {
  await tester.tap(find.text('Sign up with email'));
  await tester.pumpAndSettle();
}

/// The "Already have an account? Sign in" / "New to Herculex? …" link.
Finder _modeToggle(String lead) =>
    find.textContaining(lead, findRichText: true);

Future<void> _switchToSignIn(WidgetTester tester) async {
  await tester.tap(_modeToggle('Already have an account?'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'sign-up awaiting email confirmation shows an inbox notice and keeps '
    'the form',
    (tester) async {
      final (_, container) = await _pump(
        tester,
        throwOnRegister: const EmailConfirmationPending(),
      );
      await _openEmailForm(tester);

      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'athlete@example.com');
      await tester.enterText(fields.at(1), 'long-enough-password');
      await tester.tap(find.text('Create account'));
      await tester.pump();

      final notice = container.read(inAppNotificationControllerProvider);
      expect(notice.current?.label, 'Confirm your email');
      expect(notice.current?.value, contains('Check your inbox'));
      expect(find.text('Create account'), findsOneWidget);
      expect(find.text(_introHeadline), findsNothing);

      // Let the notice's dismiss timer run out before the test ends.
      await tester.pump(const Duration(seconds: 10));
    },
  );

  testWidgets(
    'a session arriving while on the email form (the confirmation link '
    'opening the app) moves on to the intro',
    (tester) async {
      final (service, _) = await _pump(tester);
      await _openEmailForm(tester);
      expect(find.text(_introHeadline), findsNothing);

      service.emit(
        const AuthSession(
          uid: 'confirmed',
          email: 'athlete@example.com',
          provider: AuthProvider.emailPassword,
          isEmailVerified: true,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(_introHeadline), findsOneWidget);
    },
  );

  testWidgets(
    'sign-up for an address that already has an account switches to sign '
    'in, keeps what was typed, and says why',
    (tester) async {
      final (_, container) = await _pump(
        tester,
        throwOnRegister: const AccountAlreadyExists(),
      );
      await _openEmailForm(tester);

      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'athlete@example.com');
      await tester.enterText(fields.at(1), 'long-enough-password');
      await tester.tap(find.text('Create account'));
      await tester.pumpAndSettle();

      final notice = container.read(inAppNotificationControllerProvider);
      expect(notice.current?.value, contains('already have an account'));
      expect(find.text('Welcome back'), findsOneWidget);
      expect(find.text('Create your account'), findsNothing);
      expect(find.text('athlete@example.com'), findsOneWidget);

      await tester.pump(const Duration(seconds: 10));
    },
  );

  testWidgets('moving forward slides the next page in from the right, and '
      'going back slides it in from the left', (tester) async {
    await _pump(tester);

    // Welcome → email form: forward.
    await tester.tap(find.text('Sign up with email'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.text('HERCULEX'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Create your account')).dx,
      greaterThan(tester.getTopLeft(find.text('HERCULEX')).dx),
    );
    await tester.pumpAndSettle();
    expect(find.text('HERCULEX'), findsNothing);

    // Create account → sign in: forward.
    await tester.tap(_modeToggle('Already have an account?'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.text('Create your account'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Welcome back')).dx,
      greaterThan(tester.getTopLeft(find.text('Create your account')).dx),
    );
    await tester.pumpAndSettle();
    expect(find.text('Create your account'), findsNothing);

    // Sign in → create account: back.
    await tester.tap(_modeToggle('New to Herculex?'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(
      tester.getTopLeft(find.text('Create your account')).dx,
      lessThan(tester.getTopLeft(find.text('Welcome back')).dx),
    );
    await tester.pumpAndSettle();
    expect(find.text('Welcome back'), findsNothing);
  });

  testWidgets('sign-up shows the password rule; sign-in shows Forgot '
      'password instead', (tester) async {
    await _pump(tester);
    await _openEmailForm(tester);

    expect(find.text('At least 8 characters'), findsOneWidget);
    expect(find.text('Forgot password?'), findsNothing);

    await _switchToSignIn(tester);

    expect(find.text('At least 8 characters'), findsNothing);
    expect(find.text('Forgot password?'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
  });

  testWidgets('sign-up and sign-in each carry their own badge and colour, '
      'so the two forms never look alike', (tester) async {
    await _pump(tester);
    await _openEmailForm(tester);

    expect(find.text('New account'), findsOneWidget);
    final signUp = tester.widget<Icon>(
      find.byIcon(Icons.person_add_alt_1_rounded),
    );

    await _switchToSignIn(tester);

    expect(find.text('New account'), findsNothing);
    expect(find.byIcon(Icons.person_add_alt_1_rounded), findsNothing);
    expect(find.text('Returning member'), findsOneWidget);
    final signIn = tester.widget<Icon>(find.byIcon(Icons.login_rounded));
    expect(signIn.color, isNot(signUp.color));
  });

  testWidgets('the email form runs to the bottom edge instead of stopping '
      'in a strip above the home indicator', (tester) async {
    tester.view.padding = const FakeViewPadding(bottom: _homeIndicator * 3);
    await _pump(tester, screen: _iphone);
    await _openEmailForm(tester);

    final form = tester.getRect(find.byType(SingleChildScrollView));
    expect(form.bottom, _iphone.height);
  });

  testWidgets('pinned links on the welcome page still clear the home '
      'indicator', (tester) async {
    tester.view.padding = const FakeViewPadding(bottom: _homeIndicator * 3);
    await _pump(tester, screen: _iphone);

    final link = tester.getRect(_modeToggle('Already have an account?'));
    expect(link.bottom, lessThanOrEqualTo(_iphone.height - _homeIndicator));
  });

  for (final signIn in [false, true]) {
    testWidgets(
      'the ${signIn ? 'sign-in' : 'sign-up'} button and the links under it '
      'scroll with the form instead of being pinned over it',
      (tester) async {
        await _pump(tester, screen: _iphone);
        await _openEmailForm(tester);
        if (signIn) await _switchToSignIn(tester);

        final scroll = find.byType(SingleChildScrollView);
        final cta = find.text(signIn ? 'Sign in' : 'Create account');
        expect(find.descendant(of: scroll, matching: cta), findsOneWidget);
        expect(
          find.descendant(
            of: scroll,
            matching: _modeToggle(
              signIn ? 'New to Herculex?' : 'Already have an account?',
            ),
          ),
          findsOneWidget,
        );
        // Straight under the password, above the other ways in.
        expect(
          tester.getTopLeft(cta).dy,
          lessThan(tester.getTopLeft(find.text('Continue with Apple')).dy),
        );
      },
    );
  }

  for (final signIn in [false, true]) {
    testWidgets(
      'with the keyboard up, the password field stays in view while the '
      'email is typed (${signIn ? 'sign in' : 'sign up'})',
      (tester) async {
        await _pump(tester, screen: _iphone);
        await _openEmailForm(tester);
        if (signIn) await _switchToSignIn(tester);

        tester.view.viewInsets = const FakeViewPadding(bottom: _keyboard * 3);
        await tester.tap(find.byType(TextField).at(0));
        await tester.pumpAndSettle();

        final viewport = tester.getRect(find.byType(SingleChildScrollView));
        final email = tester.getRect(find.byType(TextField).at(0));
        final password = tester.getRect(find.byType(TextField).at(1));
        expect(email.top, greaterThanOrEqualTo(viewport.top));
        expect(password.bottom, lessThanOrEqualTo(viewport.bottom));
        expect(viewport.bottom, lessThanOrEqualTo(_iphone.height - _keyboard));
      },
    );
  }

  testWidgets(
    'the first setup page can sign out of the wrong account, and the next '
    'sign-in starts setup again',
    (tester) async {
      final (service, _) = await _pump(tester);
      const wrong = AuthSession(
        uid: 'wrong',
        email: 'wrong@example.com',
        provider: AuthProvider.google,
        isEmailVerified: true,
      );
      service.emit(wrong);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Use a different account'));
      await tester.pumpAndSettle();

      expect(service.signOutCalls, 1);
      // What Supabase reports once the sign-out has happened.
      service.emit(null);
      await tester.pumpAndSettle();
      expect(find.text(_introHeadline), findsNothing);
      expect(find.text('Sign up with email'), findsOneWidget);

      service.emit(
        const AuthSession(
          uid: 'right',
          email: 'right@example.com',
          provider: AuthProvider.google,
          isEmailVerified: true,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(_introHeadline), findsOneWidget);
    },
  );

  testWidgets('without an account there is nothing to sign out of', (
    tester,
  ) async {
    await _pump(tester);
    await tester.tap(find.text('Continue without an account'));
    await tester.pumpAndSettle();

    expect(find.text(_introHeadline), findsOneWidget);
    expect(find.text('Use a different account'), findsNothing);
  });
}
