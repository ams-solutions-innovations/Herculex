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

/// Dragging the nav bar's lens across the real shell opens the tab it is let
/// go over, and the pages slide there with it.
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

  Offset iconCentre(WidgetTester tester, IconData icon) => tester.getCenter(
    find.descendant(of: find.byType(HxNavBar), matching: find.byIcon(icon)),
  );

  double pageOf(WidgetTester tester) =>
      tester.widget<PageView>(find.byType(PageView).first).controller!.page!;

  testWidgets(
    'dragging the lens along the bar opens the tab it is let go over',
    (tester) async {
      final container = await pumpShell(tester, tab: 0);
      expect(container.read(mainTabIndexProvider), 0);

      final gesture = await tester.startGesture(
        iconCentre(tester, Icons.grid_view_rounded),
      );
      await gesture.moveTo(iconCentre(tester, Icons.bedtime_rounded));
      await gesture.moveTo(iconCentre(tester, Icons.fitness_center_rounded));
      await gesture.up();
      await settle(tester, frames: 20);

      expect(container.read(mainTabIndexProvider), MainTab.train.index);
      expect(pageOf(tester), closeTo(MainTab.train.index.toDouble(), 0.01));
      await close(tester, container);
    },
  );

  testWidgets('letting go over the tab you are on does not switch', (
    tester,
  ) async {
    final container = await pumpShell(tester, tab: 1);

    final gesture = await tester.startGesture(
      iconCentre(tester, Icons.restaurant_rounded),
    );
    await gesture.moveBy(const Offset(60, 0));
    await gesture.moveTo(iconCentre(tester, Icons.restaurant_rounded));
    await gesture.up();
    await settle(tester, frames: 10);

    expect(container.read(mainTabIndexProvider), 1);
    expect(pageOf(tester), closeTo(1, 0.01));
    await close(tester, container);
  });

  testWidgets('the lens slides to the tab you tap', (tester) async {
    final container = await pumpShell(tester, tab: 0);
    final before = tester.getCenter(
      find.byKey(const ValueKey('hx-nav-bubble')),
    );

    await tester.tap(
      find.descendant(
        of: find.byType(HxNavBar),
        matching: find.byIcon(Icons.person_rounded),
      ),
    );
    await settle(tester, frames: 20);

    final after = tester.getCenter(find.byKey(const ValueKey('hx-nav-bubble')));
    expect(after.dx, greaterThan(before.dx));
    expect(
      (after.dx - iconCentre(tester, Icons.person_rounded).dx).abs(),
      lessThan(1),
    );
    await close(tester, container);
  });
}
