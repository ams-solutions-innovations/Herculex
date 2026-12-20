import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/components/hx_nav_bar.dart';
import 'package:herculex/features/shell/main_scaffold.dart';
import 'package:herculex/services/platform/app_shortcuts_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/test_database.dart';

/// With a home indicator, every tab's scroll area runs to the real bottom of
/// the screen: content scrolls on under the nav bar instead of stopping in a
/// hard line above the indicator.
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

  Future<ProviderContainer> pumpShell(
    WidgetTester tester, {
    required int tab,
  }) async {
    // A phone layout, so below the tablet breakpoint, but wider than a real
    // phone: the test font is wide enough to overflow some rows at 390.
    addTearDown(tester.view.reset);
    // An iPhone's home indicator: 34 logical px.
    tester.view.padding = FakeViewPadding(
      bottom: 34 * tester.view.devicePixelRatio,
    );
    tester.view.viewPadding = tester.view.padding;
    tester.view.physicalSize =
        const Size(700, 600) * tester.view.devicePixelRatio;
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        appDatabaseProvider.overrideWithValue(db),
        mainTabIndexProvider.overrideWith((ref) => tab),
        appShortcutsControllerProvider.overrideWithValue(null),
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: MainScaffold()),
      ),
    );
    await settle(tester);
    return container;
  }

  Future<void> close(WidgetTester tester, ProviderContainer container) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 50));
    await tester.runAsync(() async => container.dispose());
    // Let queries already in flight finish, or `db.close()` waits forever.
    await settle(tester);
  }

  const tabs = <({MainTab tab, String label})>[
    (tab: MainTab.home, label: 'Dashboard'),
    (tab: MainTab.food, label: 'Nutrition'),
    (tab: MainTab.sleep, label: 'Sleep'),
    (tab: MainTab.train, label: 'Workouts'),
    (tab: MainTab.you, label: 'Profile'),
  ];

  for (final t in tabs) {
    testWidgets('${t.label} scrolls to the bottom edge of the screen', (
      tester,
    ) async {
      final container = await pumpShell(tester, tab: t.tab.index);
      final screenBottom = tester.getRect(find.byType(MainScaffold)).bottom;

      // The tab's outermost vertical scroll area: the first one on screen.
      final scrollables = find
          .descendant(
            of: find.byType(PageView).first,
            matching: find.byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            ),
          )
          .evaluate()
          .where((e) => _onScreen(tester, e));
      expect(scrollables, isNotEmpty);
      final box = scrollables.first.renderObject! as RenderBox;
      final bottom = box.localToGlobal(Offset(0, box.size.height)).dy;
      expect(
        bottom,
        closeTo(screenBottom, 0.5),
        reason: '${t.label}: its scroll area stops above the screen edge',
      );
      await close(tester, container);
    });
  }
}

bool _onScreen(WidgetTester tester, Element e) {
  final box = e.renderObject as RenderBox?;
  if (box == null || !box.hasSize) return false;
  final left = box.localToGlobal(Offset.zero).dx;
  return left >= -1 &&
      left < tester.view.physicalSize.width / tester.view.devicePixelRatio;
}
