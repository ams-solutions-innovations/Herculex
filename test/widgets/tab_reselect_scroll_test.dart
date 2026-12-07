import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/components/hx_nav_bar.dart';
import 'package:herculex/features/dashboard/presentation/dashboard_view.dart';
import 'package:herculex/features/nutrition/presentation/views/nutrition_view.dart';
import 'package:herculex/features/profile/presentation/profile_view.dart';
import 'package:herculex/features/shell/main_scaffold.dart';
import 'package:herculex/features/workouts/presentation/views/workouts_view.dart';
import 'package:herculex/services/platform/app_shortcuts_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/test_database.dart';

/// Tapping the tab you are already on goes back to its top.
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

  /// The tab's outermost vertical scroll position.
  ScrollPosition positionOf(WidgetTester tester, Type view) => tester
      .state<ScrollableState>(
        find
            .descendant(
              of: find.byType(view),
              matching: find.byWidgetPredicate(
                (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
              ),
            )
            .first,
      )
      .position;

  Future<void> tapTab(WidgetTester tester, IconData icon) async {
    await tester.tap(
      find.descendant(of: find.byType(HxNavBar), matching: find.byIcon(icon)),
    );
    await settle(tester);
  }

  const tabs = <({String name, int index, Type view, IconData icon})>[
    (
      name: 'Dashboard',
      index: 0,
      view: DashboardView,
      icon: Icons.grid_view_rounded,
    ),
    (
      name: 'Nutrition',
      index: 1,
      view: NutritionView,
      icon: Icons.restaurant_rounded,
    ),
    (
      name: 'Workouts',
      index: 2,
      view: WorkoutsView,
      icon: Icons.fitness_center_rounded,
    ),
    (name: 'Profile', index: 3, view: ProfileView, icon: Icons.person_rounded),
  ];

  for (final tab in tabs) {
    testWidgets('tapping the current ${tab.name} tab scrolls to the top', (
      tester,
    ) async {
      final container = await pumpShell(tester, tab: tab.index);
      // Close in `finally`: a failed expectation that leaves the shell
      // mounted keeps database streams open and `db.close()` never returns.
      try {
        await tester.drag(find.byType(tab.view), const Offset(0, -500));
        await settle(tester);
        expect(positionOf(tester, tab.view).pixels, greaterThan(0));

        await tapTab(tester, tab.icon);

        expect(positionOf(tester, tab.view).pixels, 0);
        expect(container.read(mainTabIndexProvider), tab.index);
      } finally {
        await close(tester, container);
      }
    });
  }

  testWidgets('tapping another tab only switches', (tester) async {
    final container = await pumpShell(tester, tab: 3);
    try {
      await tapTab(tester, Icons.grid_view_rounded);

      expect(container.read(mainTabIndexProvider), 0);
      expect(container.read(mainTabReselectProvider), 0);
    } finally {
      await close(tester, container);
    }
  });
}
