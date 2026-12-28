import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/design_system/components/hx_top_tabs.dart';
import 'package:herculex/features/watch/application/watch_layout_provider.dart';
import 'package:herculex/features/watch/presentation/views/my_watch_view.dart';
import 'package:herculex/features/workouts/application/workout_options_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<ProviderContainer> pump(
    WidgetTester tester, {
    Map<String, Object> saved = const {},
  }) async {
    tester.view.physicalSize = const Size(1080, 4800);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues(saved);
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: MyWatchView()),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  Finder tile(String id) => find.byKey(ValueKey('preview-$id'));
  Finder switchFor(String id) => find.descendant(
    of: find.byKey(ValueKey('row-$id')),
    matching: find.byType(Switch),
  );
  Future<void> openTab(WidgetTester tester, String name) async {
    await tester.tap(
      find.descendant(of: find.byType(HxTopTabs), matching: find.text(name)),
    );
    await tester.pumpAndSettle();
  }

  Color cardColour(WidgetTester tester) {
    final box = tester.widget<Container>(tile('workout'));
    return (box.decoration! as BoxDecoration).color!;
  }

  testWidgets('the preview starts as the watch does', (tester) async {
    await pump(tester);

    for (final id in ['workout', 'food', 'readiness', 'water']) {
      expect(tile(id), findsOneWidget, reason: id);
    }
    expect(tile('fasting'), findsNothing);
    expect(tile('heart'), findsNothing);
    expect(cardColour(tester), const Color(0xFF0A84FF));
  });

  testWidgets('hiding a tile removes it from the preview', (tester) async {
    final container = await pump(tester);

    await tester.tap(switchFor('food'));
    await tester.pumpAndSettle();

    expect(tile('food'), findsNothing);
    expect(tile('water'), findsOneWidget);
    expect(
      container
          .read(watchLayoutProvider)
          .tiles
          .firstWhere((t) => t.id == 'food')
          .shown,
      isFalse,
    );
  });

  testWidgets('Workout cannot be hidden', (tester) async {
    await pump(tester);

    expect(tester.widget<Switch>(switchFor('workout')).onChanged, isNull);
  });

  testWidgets('a fourth small tile has no room until it is moved up', (
    tester,
  ) async {
    await pump(tester);

    await tester.tap(switchFor('heart'));
    await tester.pumpAndSettle();
    expect(tile('heart'), findsNothing);
    expect(find.text('No room on Home'), findsOneWidget);

    // Drag Heart to the top of the list.
    final grip = find.byKey(const ValueKey('grip-heart'));
    final top = tester.getCenter(find.byKey(const ValueKey('grip-workout')));
    final start = tester.getCenter(grip);
    final drag = await tester.startGesture(start);
    await tester.pump(const Duration(milliseconds: 100));
    // In steps, as a finger moves: the list makes room row by row.
    final end = top - const Offset(0, 40);
    for (var step = 1; step <= 10; step++) {
      await drag.moveTo(Offset.lerp(start, end, step / 10)!);
      await tester.pump(const Duration(milliseconds: 100));
    }
    await drag.up();
    await tester.pumpAndSettle();

    expect(tile('heart'), findsOneWidget);
    expect(tile('water'), findsNothing);
    // Heart leads, so the big card sits under the tiles.
    expect(
      tester.getTopLeft(tile('workout')).dy,
      greaterThan(tester.getTopLeft(tile('heart')).dy),
    );
    expect(
      tester.getTopLeft(tile('heart')).dx,
      lessThan(tester.getTopLeft(tile('food')).dx),
    );
  });

  testWidgets('picking Sage recolours the preview', (tester) async {
    final container = await pump(tester);

    await openTab(tester, 'Colours');
    await tester.tap(find.text('Sage'));
    await tester.pumpAndSettle();

    expect(cardColour(tester), const Color(0xFF4BE3A0));
    expect(container.read(watchLayoutProvider).colours, 'sage');
  });

  testWidgets('Weight, reps and Log set have no switch', (tester) async {
    final container = await pump(tester);

    await openTab(tester, 'Workout');

    expect(find.text('Weight, reps and Log set'), findsOneWidget);
    expect(switchFor('fixed'), findsNothing);
    for (final id in ['heart', 'weightColours', 'autoRest', 'askKeep', 'rpe']) {
      expect(switchFor(id), findsOneWidget, reason: id);
    }

    await tester.tap(switchFor('autoRest'));
    await tester.pumpAndSettle();
    expect(container.read(watchLayoutProvider).switches.autoRest, isFalse);
  });

  testWidgets('RPE cannot be switched on while the phone does not record it', (
    tester,
  ) async {
    await pump(tester, saved: {rpeEnabledPrefsKey: false});

    await openTab(tester, 'Workout');

    final control = tester.widget<Switch>(switchFor('rpe'));
    expect(control.value, isFalse);
    expect(control.onChanged, isNull);
    expect(find.text('Off in workout settings'), findsOneWidget);
  });
}
