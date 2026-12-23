import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/notifications/in_app_notification_controller.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/features/onboarding/application/permission_providers.dart';
import 'package:herculex/features/onboarding/presentation/views/onboarding_view.dart';
import 'package:herculex/services/platform/app_permissions.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakePermissions implements AppPermissions {
  _FakePermissions({
    this.onboardingPermissions = const [
      AppPermission.notifications,
      AppPermission.camera,
    ],
    this.refused = const {},
    this.alreadyGranted = const {},
  });

  @override
  final List<AppPermission> onboardingPermissions;
  final Set<AppPermission> refused;
  final Set<AppPermission> alreadyGranted;
  final requested = <AppPermission>[];

  @override
  Future<bool> isGranted(AppPermission permission) async =>
      alreadyGranted.contains(permission);

  @override
  Future<bool> request(AppPermission permission) async {
    requested.add(permission);
    return !refused.contains(permission);
  }
}

const _ios = PlatformCapabilities(isWeb: false, platform: TargetPlatform.iOS);
const _android = PlatformCapabilities(
  isWeb: false,
  platform: TargetPlatform.android,
);

const _activityTitle = 'How active are you right now?';
const _notificationsTitle = 'Notifications';
const _cameraTitle = 'Camera';
const _summaryCta = 'Start training';

Future<ProviderContainer> _pumpToActivity(
  WidgetTester tester,
  _FakePermissions permissions, {
  PlatformCapabilities platform = _ios,
  bool reduceMotion = false,
}) async {
  tester.view.devicePixelRatio = 3;
  tester.view.physicalSize = const Size(393, 852) * 3;
  addTearDown(tester.view.reset);

  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      platformCapabilitiesProvider.overrideWithValue(platform),
      appPermissionsProvider.overrideWithValue(permissions),
    ],
  );
  addTearDown(container.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(disableAnimations: reduceMotion),
          child: child!,
        ),
        home: const OnboardingView(),
      ),
    ),
  );
  await tester.pumpAndSettle();

  await _tap(tester, 'Continue without an account');
  await _tap(tester, 'Skip intro');
  await _tap(tester, 'Muscle Gain');
  await _tap(tester, 'Next');
  await _tap(tester, 'Next'); // details, all optional
  await _tap(tester, 'Active');
  expect(find.text(_activityTitle), findsOneWidget);
  return container;
}

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text));
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

InAppNotificationState _notices(ProviderContainer c) =>
    c.read(inAppNotificationControllerProvider);

void main() {
  // App Review 5.1.1(iv): the screen in front of a system prompt has one
  // button, and it always leads to the prompt. Our own company's app was
  // rejected for "Not now" and again for "Grant Permission".
  group('on iPhone', () {
    testWidgets('each permission screen has one way on: Continue', (
      tester,
    ) async {
      final permissions = _FakePermissions();
      await _pumpToActivity(tester, permissions);
      await _tap(tester, 'Next');

      for (final title in [_notificationsTitle, _cameraTitle]) {
        expect(find.text(title), findsOneWidget);
        expect(find.text('Continue'), findsOneWidget);
        for (final banned in ['Not now', 'Allow', 'Skip']) {
          expect(find.text(banned), findsNothing, reason: banned);
        }
        expect(find.byTooltip('Back'), findsNothing);
        expect(find.byType(TextButton), findsNothing);
        await _tap(tester, 'Continue');
      }

      expect(permissions.requested, [
        AppPermission.notifications,
        AppPermission.camera,
      ]);
      expect(find.text(_summaryCta), findsOneWidget);
    });

    testWidgets('a refusal never blocks and never pushes to Settings', (
      tester,
    ) async {
      final permissions = _FakePermissions(
        refused: const {AppPermission.notifications},
      );
      final container = await _pumpToActivity(tester, permissions);
      await _tap(tester, 'Next');

      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(find.text(_cameraTitle), findsOneWidget);
      final notice = _notices(container).current!;
      expect(notice.value, contains('Notifications'));
      expect(notice.actionLabel, isNull);
      await tester.pump(const Duration(seconds: 12));
    });

    testWidgets('Back from the summary returns to the questions', (
      tester,
    ) async {
      await _pumpToActivity(tester, _FakePermissions());
      await _tap(tester, 'Next');
      await _tap(tester, 'Continue');
      await _tap(tester, 'Continue');

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();

      expect(find.text(_activityTitle), findsOneWidget);
    });
  });

  group('on Android', () {
    testWidgets('Not now moves on and asks for nothing', (tester) async {
      final permissions = _FakePermissions();
      final container = await _pumpToActivity(
        tester,
        permissions,
        platform: _android,
      );
      await _tap(tester, 'Next');

      await _tap(tester, 'Not now');
      await _tap(tester, 'Not now');

      expect(permissions.requested, isEmpty);
      expect(_notices(container).current, isNull);
      expect(find.text(_summaryCta), findsOneWidget);
    });

    testWidgets('Continue asks the system', (tester) async {
      final permissions = _FakePermissions();
      await _pumpToActivity(tester, permissions, platform: _android);
      await _tap(tester, 'Next');
      expect(find.text('Allow'), findsNothing);

      await _tap(tester, 'Continue');

      expect(permissions.requested, [AppPermission.notifications]);
      expect(find.text(_cameraTitle), findsOneWidget);
    });

    testWidgets('Back walks the permission screens and asks for nothing', (
      tester,
    ) async {
      final permissions = _FakePermissions();
      await _pumpToActivity(tester, permissions, platform: _android);
      await _tap(tester, 'Next');
      await _tap(tester, 'Not now');
      expect(find.text(_cameraTitle), findsOneWidget);

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text(_notificationsTitle), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();

      expect(find.text(_activityTitle), findsOneWidget);
      expect(permissions.requested, isEmpty);
    });
  });

  testWidgets('a refused health request points at the in-app switch', (
    tester,
  ) async {
    final permissions = _FakePermissions(
      onboardingPermissions: const [AppPermission.health],
      refused: const {AppPermission.health},
    );
    final container = await _pumpToActivity(tester, permissions);
    await _tap(tester, 'Next');

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(_notices(container).current!.value, contains('Data & Library'));
    expect(find.text(_summaryCta), findsOneWidget);
    await tester.pump(const Duration(seconds: 12));
  });

  testWidgets('an already granted permission says so and just continues', (
    tester,
  ) async {
    final permissions = _FakePermissions(
      onboardingPermissions: const [AppPermission.camera],
      alreadyGranted: const {AppPermission.camera},
    );
    await _pumpToActivity(tester, permissions, platform: _android);
    await _tap(tester, 'Next');

    expect(find.text('Already allowed'), findsOneWidget);
    expect(find.text('Not now'), findsNothing);

    await _tap(tester, 'Continue');
    expect(permissions.requested, isEmpty);
    expect(find.text(_summaryCta), findsOneWidget);
  });

  testWidgets('with nothing to ask, activity leads straight to the summary', (
    tester,
  ) async {
    await _pumpToActivity(
      tester,
      _FakePermissions(onboardingPermissions: const []),
    );

    await _tap(tester, 'Next');

    expect(find.text(_summaryCta), findsOneWidget);
    expect(find.text('Import from Hevy'), findsOneWidget);
    expect(
      find.textContaining('Settings → Data & Library → Import workouts'),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text(_activityTitle), findsOneWidget);
  });

  testWidgets('the steps work with reduced motion', (tester) async {
    await _pumpToActivity(tester, _FakePermissions(), reduceMotion: true);

    await tester.tap(find.text('Next'));
    await tester.pump();
    await tester.pump();

    expect(find.text(_notificationsTitle), findsOneWidget);
    expect(find.text(_activityTitle), findsNothing);
  });

  for (final platform in [_ios, _android]) {
    testWidgets('every group fits an iPhone-sized ${platform.platform.name} '
        'screen', (tester) async {
      await _pumpToActivity(
        tester,
        _FakePermissions(onboardingPermissions: AppPermission.values),
        platform: platform,
      );
      await _tap(tester, 'Next');

      const titles = [
        'Notifications',
        'Camera',
        'Microphone and speech',
        'Health data',
        'Calendar',
        'Workout bubble',
      ];
      for (final title in titles) {
        expect(find.text(title), findsOneWidget, reason: title);
        expect(tester.takeException(), isNull, reason: title);
        await _tap(tester, 'Continue');
      }
      expect(find.text(_summaryCta), findsOneWidget);
    });
  }
}
