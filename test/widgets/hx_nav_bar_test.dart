import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/components/hx_nav_bar.dart';
import 'package:herculex/design_system/components/hx_nav_lens.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

void main() {
  Widget harness({
    int currentIndex = 0,
    ValueChanged<int>? onTap,
    bool quickAddOpen = false,
    VoidCallback? onQuickAddTap,
  }) => MaterialApp(
    theme: AppTheme.darkTheme,
    home: Scaffold(
      bottomNavigationBar: HxNavBar(
        currentIndex: currentIndex,
        onTap: onTap ?? (_) {},
        quickAddOpen: quickAddOpen,
        onQuickAddTap: onQuickAddTap ?? () {},
      ),
    ),
  );

  testWidgets('renders all 5 destinations plus the quick-add button', (
    tester,
  ) async {
    await tester.pumpWidget(harness());

    expect(find.byIcon(Icons.grid_view_rounded), findsOneWidget);
    expect(find.byIcon(Icons.restaurant_rounded), findsOneWidget);
    expect(find.byIcon(Icons.bedtime_rounded), findsOneWidget);
    expect(find.byIcon(Icons.fitness_center_rounded), findsOneWidget);
    expect(find.byIcon(Icons.person_rounded), findsOneWidget);
    expect(find.byIcon(Icons.add_rounded), findsOneWidget);
  });

  testWidgets('tapping a destination reports its index', (tester) async {
    int? tapped;
    await tester.pumpWidget(harness(onTap: (i) => tapped = i));

    await tester.tap(find.byIcon(Icons.restaurant_rounded));
    expect(tapped, 1);

    await tester.tap(find.byIcon(Icons.bedtime_rounded));
    expect(tapped, 2);

    await tester.tap(find.byIcon(Icons.fitness_center_rounded));
    expect(tapped, 3);

    await tester.tap(find.byIcon(Icons.person_rounded));
    expect(tapped, 4);
  });

  testWidgets('the selection uses the primary colour on every tab including Sleep', (
    tester,
  ) async {
    Color bubble() {
      final box = tester.widget<DecoratedBox>(
        find.byKey(const ValueKey('hx-nav-bubble')),
      );
      return (box.decoration as BoxDecoration).color!;
    }

    await tester.pumpWidget(harness(currentIndex: 2));
    final hx = tester.element(find.byType(HxNavBar)).hx;
    expect(bubble(), hx.primary);

    await tester.pumpWidget(harness(currentIndex: 1));
    await tester.pumpAndSettle();
    expect(bubble(), hx.primary);
  });

  // The icon sits on the bubble, so it has to stand out from it in every
  // theme, including the ones whose recovery colour is pale.
  test('the selected icon reads against its bubble in every theme', () {
    double contrast(Color a, Color b) {
      final hi = a.computeLuminance(), lo = b.computeLuminance();
      return (hi > lo ? hi + 0.05 : lo + 0.05) /
          (hi > lo ? lo + 0.05 : hi + 0.05);
    }

    for (final theme in AppColorTheme.values) {
      for (final brightness in Brightness.values) {
        final hx = HxColors.of(brightness, theme);
        final (:fill, :icon) = HxNavBar.selectionColors(hx, 2);
        expect(
          contrast(fill, icon),
          greaterThanOrEqualTo(3),
          reason: '$theme $brightness',
        );
      }
    }
  });

  testWidgets('tapping the + reports quick-add rather than a tab index', (
    tester,
  ) async {
    var quickAddTaps = 0;
    int? tabTap;
    await tester.pumpWidget(
      harness(onTap: (i) => tabTap = i, onQuickAddTap: () => quickAddTaps++),
    );

    await tester.tap(find.byIcon(Icons.add_rounded));

    expect(quickAddTaps, 1);
    expect(tabTap, isNull);
  });

  testWidgets('the + rotates open when quickAddOpen is true', (tester) async {
    await tester.pumpWidget(harness(quickAddOpen: true));
    await tester.pumpAndSettle();

    final rotation = tester.widget<AnimatedRotation>(
      find.byType(AnimatedRotation),
    );
    expect(rotation.turns, 0.125);
  });

  group('dragging the lens', () {
    Offset slotCentre(WidgetTester tester, int slot) {
      final bar = tester.getRect(find.byType(GestureDetector).first);
      final inner = bar.width - 16;
      return Offset(bar.left + 8 + inner / 5 * (slot + 0.5), bar.center.dy);
    }

    testWidgets('releasing over another destination opens it', (tester) async {
      final taps = <int>[];
      await tester.pumpWidget(harness(onTap: taps.add));

      final gesture = await tester.startGesture(slotCentre(tester, 0));
      await gesture.moveTo(slotCentre(tester, 2));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      expect(taps, [2]);
    });

    testWidgets('releasing where it started changes nothing', (tester) async {
      final taps = <int>[];
      await tester.pumpWidget(harness(currentIndex: 1, onTap: taps.add));

      final gesture = await tester.startGesture(slotCentre(tester, 1));
      await gesture.moveBy(const Offset(30, 0));
      await gesture.moveTo(slotCentre(tester, 1));
      await gesture.up();
      await tester.pumpAndSettle();

      expect(taps, isEmpty);
    });

    testWidgets('it ticks once for each destination it crosses', (
      tester,
    ) async {
      var ticks = 0;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'HapticFeedback.vibrate' &&
              call.arguments == 'HapticFeedbackType.selectionClick') {
            ticks++;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await tester.pumpWidget(harness());

      final gesture = await tester.startGesture(slotCentre(tester, 0));
      await gesture.moveBy(const Offset(40, 0)); // past the slop, still slot 0
      await gesture.moveTo(slotCentre(tester, 1));
      await gesture.moveTo(slotCentre(tester, 2));
      await gesture.moveTo(slotCentre(tester, 3));
      await gesture.up();
      await tester.pumpAndSettle();

      // 0 → 1 → 2 → 3 is three crossings.
      expect(ticks, 3);
    });

    testWidgets('the lens swells while held and settles when let go', (
      tester,
    ) async {
      await tester.pumpWidget(harness());
      Size lens() =>
          tester.getSize(find.byKey(const ValueKey('hx-nav-bubble')));
      final rest = lens();

      final gesture = await tester.startGesture(slotCentre(tester, 0));
      await gesture.moveTo(slotCentre(tester, 1));
      await tester.pump(); // the grow starts on the first frame
      await tester.pump(const Duration(milliseconds: 400));
      expect(lens().height, greaterThan(rest.height));

      await gesture.up();
      await tester.pumpAndSettle();
      expect(lens().height, rest.height);
    });

    testWidgets(
      'Reduce Motion: it still follows the finger, without swelling',
      (tester) async {
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(reduceMotion: true);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        final taps = <int>[];
        await tester.pumpWidget(harness(onTap: taps.add));
        final rest = tester.getSize(
          find.byKey(const ValueKey('hx-nav-bubble')),
        );

        final gesture = await tester.startGesture(slotCentre(tester, 0));
        await gesture.moveTo(slotCentre(tester, 3));
        await tester.pump(const Duration(milliseconds: 400));
        expect(
          tester.getSize(find.byKey(const ValueKey('hx-nav-bubble'))),
          rest,
        );
        // And it is already under the finger, not still springing there.
        final lensCentre = tester.getCenter(
          find.byKey(const ValueKey('hx-nav-bubble')),
        );
        expect((lensCentre.dx - slotCentre(tester, 3).dx).abs(), lessThan(1));

        await gesture.up();
        await tester.pumpAndSettle();
        expect(taps, [3]);
      },
    );

    testWidgets('it rides the page position when the shell passes one', (
      tester,
    ) async {
      final page = ValueNotifier<double>(0);
      addTearDown(page.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            bottomNavigationBar: HxNavBar(
              currentIndex: 0,
              pagePosition: page,
              onTap: (_) {},
              quickAddOpen: false,
              onQuickAddTap: () {},
            ),
          ),
        ),
      );
      final start = tester.getCenter(
        find.byKey(const ValueKey('hx-nav-bubble')),
      );

      page.value = 2;
      await tester.pumpAndSettle();

      final end = tester.getCenter(find.byKey(const ValueKey('hx-nav-bubble')));
      expect(end.dx, greaterThan(start.dx));
      expect((end.dx - slotCentre(tester, 2).dx).abs(), lessThan(1));
    });
  });

  group('HxNavLensMath', () {
    test('slotAt maps a finger to a slot and holds it inside the bar', () {
      // 5 slots, 8 px inset each side, 340 wide → 64.8 px per slot.
      double at(double dx) =>
          HxNavLensMath.slotAt(dx, width: 340, count: 5, inset: 8);
      expect(at(8 + 64.8 * 0.5), closeTo(0, 1e-9));
      expect(at(8 + 64.8 * 2.5), closeTo(2, 1e-9));
      expect(at(-50), 0);
      expect(at(900), 4);
    });

    test('snap lands on the nearest slot, nudged along a flick', () {
      expect(HxNavLensMath.snap(1.4, 0, 5), 1);
      expect(HxNavLensMath.snap(1.6, 0, 5), 2);
      expect(HxNavLensMath.snap(1.4, 6, 5), 2); // flicked right
      expect(HxNavLensMath.snap(1.6, -6, 5), 1); // flicked left
      expect(HxNavLensMath.snap(3.9, 20, 5), 4); // never past the last
      expect(HxNavLensMath.snap(0.1, -20, 5), 0);
    });

    test('stretch grows with speed and is capped', () {
      expect(HxNavLensMath.stretchFor(0), 0);
      expect(HxNavLensMath.stretchFor(2), greaterThan(0));
      expect(HxNavLensMath.stretchFor(-2), HxNavLensMath.stretchFor(2));
      expect(HxNavLensMath.stretchFor(1000), lessThanOrEqualTo(0.33));
    });
  });
}
