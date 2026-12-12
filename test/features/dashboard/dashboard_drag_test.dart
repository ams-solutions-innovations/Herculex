import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/features/dashboard/application/dashboard_drag_session.dart';
import 'package:herculex/features/dashboard/application/dashboard_providers.dart';
import 'package:herculex/features/dashboard/domain/dashboard_config.dart';
import 'package:herculex/features/dashboard/presentation/dashboard_view.dart';
import 'package:herculex/features/dashboard/presentation/widgets/dashboard_draggable_tile.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
import '../../support/test_database.dart';

void main() {
  const tile = Rect.fromLTWH(0, 0, 200, 100);

  test('only the middle of a tile means stacking', () {
    DashboardDragZone zone(Offset at, {bool canStack = true}) =>
        dashboardDragZone(tile, at, canStack: canStack);

    expect(zone(tile.center), DashboardDragZone.stack);
    expect(zone(const Offset(10, 50)), DashboardDragZone.move);
    expect(zone(const Offset(100, 8)), DashboardDragZone.move);
    expect(zone(tile.center, canStack: false), DashboardDragZone.move);
  });

  group('session', () {
    late List<String> moves;
    late DashboardDragSession session;

    setUp(() {
      moves = [];
      session = DashboardDragSession(onMove: moves.add, onStackOffer: () {});
    });

    testWidgets('resting at an edge moves once', (tester) async {
      session.hover('a', DashboardDragZone.move);
      await tester.pump(const Duration(milliseconds: 100));
      expect(moves, isEmpty);
      await tester.pump(DashboardDragSession.moveDelay);
      session.hover('a', DashboardDragZone.stack);
      session.hover('a', DashboardDragZone.move);
      await tester.pump(DashboardDragSession.moveDelay);

      expect(moves, ['a']);
      expect(session.drop(), isNull);
      expect(moves, ['a']);
    });

    testWidgets('holding on the middle stacks, and does not move', (
      tester,
    ) async {
      session.hover('a', DashboardDragZone.stack);
      await tester.pump(DashboardDragSession.stackDelay);

      expect(session.stackTarget, 'a');
      expect(session.drop(), 'a');
      expect(moves, isEmpty);
    });

    testWidgets('letting go before either takes effect moves', (tester) async {
      session.hover('a', DashboardDragZone.stack);
      await tester.pump(const Duration(milliseconds: 100));

      expect(session.drop(), isNull);
      expect(moves, ['a']);
    });
  });

  group('Home', () {
    late AppDatabase db;
    setUp(() async => db = await openTestDatabase());
    tearDown(() => db.close());

    Future<ProviderContainer> pumpHome(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      // Three stackable cards, nothing else.
      final config = DashboardConfig([
        for (final type in DashboardWidgetType.values)
          DashboardWidgetConfig(
            [type],
            visible: const {
              DashboardWidgetType.quickScan,
              DashboardWidgetType.sleep,
              DashboardWidgetType.steps,
            }.contains(type),
          ),
      ]);
      SharedPreferences.setMockInitialValues({
        'dashboard_config_v1': config.encode(),
        // Already past the one-time step that turns a hidden Labs tile on.
        'dashboard_labs_promoted_v1': true,
      });
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(FakeClock(DateTime(2026, 12, 8, 12))),
        ],
      );
      addTearDown(container.dispose);
      container.read(dashboardEditModeProvider.notifier).state = true;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: const DashboardView(),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      return container;
    }

    Future<void> close(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 8));
    }

    List<String> shown(ProviderContainer c) => [
      for (final w in c.read(dashboardConfigProvider).widgets)
        if (w.visible) w.id,
    ];

    Finder tileOf(String id) => find.byWidgetPredicate(
      (w) => w is DashboardDraggableTile && w.id == id,
    );

    Future<TestGesture> pickUp(WidgetTester tester, String id) async {
      final gesture = await tester.startGesture(tester.getCenter(tileOf(id)));
      await tester.pump(const Duration(milliseconds: 300));
      return gesture;
    }

    testWidgets('dragging a card to another moves it, without stacking', (
      tester,
    ) async {
      final container = await pumpHome(tester);
      final order = shown(container);
      final first = order.first, last = order.last;

      final gesture = await pickUp(tester, last);
      final target = tester.getRect(tileOf(first));
      await gesture.moveTo(Offset(target.center.dx, target.top + 6));
      await tester.pump(const Duration(milliseconds: 400));

      expect(shown(container).first, last, reason: 'moved while still held');

      await gesture.up();
      await tester.pump(const Duration(seconds: 1));
      expect(shown(container), [last, ...order.take(order.length - 1)]);
      await close(tester);
    });

    testWidgets('holding a card on the middle of another stacks them', (
      tester,
    ) async {
      final container = await pumpHome(tester);
      final order = shown(container);
      final first = order.first, last = order.last;

      final gesture = await pickUp(tester, last);
      await gesture.moveTo(tester.getCenter(tileOf(first)));
      await tester.pump(const Duration(milliseconds: 700));
      expect(find.text('Drop to Stack'), findsOneWidget);

      await gesture.up();
      await tester.pump(const Duration(seconds: 1));
      expect(shown(container), ['$first+$last', order[1]]);
      await close(tester);
    });
  });
}
