import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/components/hx_nav_bar.dart';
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

  testWidgets('the selection is the recovery colour on Sleep only', (
    tester,
  ) async {
    Color bubble() {
      final box = tester.widget<AnimatedContainer>(
        find.descendant(
          of: find.byType(AnimatedPositioned),
          matching: find.byType(AnimatedContainer),
        ),
      );
      return (box.decoration! as BoxDecoration).color!;
    }

    await tester.pumpWidget(harness(currentIndex: 2));
    final hx = tester.element(find.byType(HxNavBar)).hx;
    expect(bubble(), hx.domainRecovery);

    await tester.pumpWidget(harness(currentIndex: 1));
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
}
