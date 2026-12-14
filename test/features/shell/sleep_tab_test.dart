import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/app/router/router.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/profile/domain/profile.dart';
import 'package:herculex/features/shell/main_scaffold.dart';
import 'package:herculex/features/shell/not_on_web_view.dart';
import 'package:herculex/features/shell/sleep_tab_view.dart';
import 'package:herculex/features/sleep/presentation/views/sleep_tracking_view.dart';
import 'package:herculex/services/platform/app_shortcuts_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/test_database.dart';

const _profile = Profile(
  goal: FitnessGoal.maintenance,
  activityLevel: ActivityLevel.active,
  weightKg: 80,
  heightCm: 180,
  ageYears: 28,
);

/// Sleep is a tab: links, notifications and Hercul's buttons select it instead
/// of stacking a second Sleep screen on top of the app.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late SharedPreferences prefs;

  setUp(() async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/quick_actions'),
      (_) async => null,
    );
    messenger.setMockMessageHandler(
      'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
      (_) async => const StandardMessageCodec().encodeMessage([null]),
    );
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    db = await openTestDatabase();
  });

  tearDown(() => db.close());

  Future<void> settle(WidgetTester tester, {int frames = 10}) async {
    for (var i = 0; i < frames; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  testWidgets('opening /sleep over another screen lands on the Sleep tab', (
    tester,
  ) async {
    addTearDown(tester.view.reset);
    tester.view.physicalSize =
        const Size(700, 900) * tester.view.devicePixelRatio;
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        appDatabaseProvider.overrideWithValue(db),
        appShortcutsControllerProvider.overrideWithValue(null),
        profileProvider.overrideWith((ref) => Stream.value(_profile)),
      ],
    );
    await tester.runAsync(() => container.read(profileProvider.future));
    final router = container.read(routerProvider)..go(AppRoutes.app);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await settle(tester);
    try {
      final shell = tester.state(find.byType(MainScaffold));
      router.push(AppRoutes.setTypesGuide).ignore();
      await settle(tester);

      router.push(AppRoutes.sleep).ignore();
      await settle(tester);

      expect(container.read(mainTabIndexProvider), MainTab.sleep.index);
      expect(find.byType(SleepTrackingView), findsOneWidget);
      // Nothing is left on top, and the shell underneath is the same one.
      expect(router.canPop(), isFalse);
      expect(tester.state(find.byType(MainScaffold)), same(shell));
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(() async => container.dispose());
      await settle(tester);
    }
  });

  testWidgets('the web build shows the phone-only note in the Sleep tab', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          platformCapabilitiesProvider.overrideWithValue(
            const PlatformCapabilities.web(),
          ),
        ],
        child: const MaterialApp(home: SleepTabView()),
      ),
    );

    expect(find.byType(NotOnWebView), findsOneWidget);
    expect(find.byType(SleepTrackingView), findsNothing);
    // Already in the app: there is nowhere to go "back" to.
    expect(find.text('Back to Herculex'), findsNothing);
  });
}
