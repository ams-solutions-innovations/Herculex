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

Future<(FakeAuthProviderService, ProviderContainer)> _pump(
  WidgetTester tester, {
  Object? throwOnRegister,
}) async {
  tester.view.physicalSize = const Size(900, 1800);
  tester.view.devicePixelRatio = 2;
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
}
