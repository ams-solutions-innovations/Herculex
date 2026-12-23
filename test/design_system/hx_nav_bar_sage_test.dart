import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/components/hx_glass.dart';
import 'package:herculex/design_system/components/hx_nav_bar.dart';
import 'package:herculex/design_system/components/hx_nav_rail.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

Future<void> _pumpBar(WidgetTester t, HxDesign design, int index) async {
  await t.pumpWidget(
    MaterialApp(
      theme: AppTheme.buildTheme(
        Brightness.light,
        AppColorTheme.classicBlue,
        design,
      ),
      home: Scaffold(
        bottomNavigationBar: HxNavBar(
          currentIndex: index,
          onTap: (_) {},
          quickAddOpen: false,
          onQuickAddTap: () {},
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
}

Finder _inBar(Finder f) =>
    find.descendant(of: find.byType(HxNavBar), matching: f);

void main() {
  testWidgets('sage shows the current page label', (t) async {
    await _pumpBar(t, HxDesign.sage, 2);
    expect(_inBar(find.text('Sleep')), findsOneWidget);
    expect(_inBar(find.text('Nutrition')), findsNothing);
  });

  testWidgets('sage calls the dashboard Home', (t) async {
    await _pumpBar(t, HxDesign.sage, 0);
    expect(_inBar(find.text('Home')), findsOneWidget);
    expect(_inBar(find.text('Dashboard')), findsNothing);
  });

  testWidgets('sage marks the current page selected', (t) async {
    await _pumpBar(t, HxDesign.sage, 3);
    expect(
      t.getSemantics(_inBar(find.bySemanticsLabel('Workouts')).first),
      isSemantics(label: 'Workouts', isSelected: true, isButton: true),
    );
  });

  testWidgets('sage nav has no blur', (t) async {
    await _pumpBar(t, HxDesign.sage, 0);
    expect(_inBar(find.byType(BackdropFilter)), findsNothing);
  });

  testWidgets('sage nav items are at least 44 px', (t) async {
    await _pumpBar(t, HxDesign.sage, 1);
    for (final icon in [Icons.grid_view_rounded, Icons.person_rounded]) {
      final box = t.getSize(
        find
            .ancestor(
              of: _inBar(find.byIcon(icon)),
              matching: find.byType(GestureDetector),
            )
            .first,
      );
      expect(box.width, greaterThanOrEqualTo(44));
      expect(box.height, greaterThanOrEqualTo(44));
    }
  });

  testWidgets('sage selection is ink on the card bar', (t) async {
    await _pumpBar(t, HxDesign.sage, 0);
    final hx = HxColors.of(
      Brightness.light,
      AppColorTheme.classicBlue,
      HxDesign.sage,
    );
    expect(
      t.widget<Text>(_inBar(find.text('Home'))).style!.color,
      hx.background,
    );
    final pill = t.widget<AnimatedContainer>(
      find
          .ancestor(
            of: _inBar(find.text('Home')),
            matching: find.byType(AnimatedContainer),
          )
          .first,
    );
    expect((pill.decoration! as BoxDecoration).color, hx.onSurface);
  });

  testWidgets('sage quick add is a dark plus on orange', (t) async {
    await _pumpBar(t, HxDesign.sage, 0);
    final plus = t.widget<Icon>(_inBar(find.byIcon(Icons.add_rounded)));
    expect(
      plus.color,
      HxColors.of(
        Brightness.light,
        AppColorTheme.classicBlue,
        HxDesign.sage,
      ).onSurface,
    );
  });

  testWidgets('standard nav is unchanged', (t) async {
    await _pumpBar(t, HxDesign.standard, 2);
    expect(_inBar(find.text('Sleep')), findsNothing);
    expect(_inBar(find.byType(BackdropFilter)), findsWidgets);
  });

  testWidgets('HxNavRail uses palette colours under Sage', (t) async {
    t.view.physicalSize = const Size(1280, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.buildTheme(
          Brightness.light,
          AppColorTheme.classicBlue,
          HxDesign.sage,
        ),
        home: Scaffold(
          body: Align(
            alignment: Alignment.centerLeft,
            child: SizedBox(
              height: 700,
              child: HxNavRail(currentIndex: 0, onTap: (_) {}),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    final rail = find.byType(HxNavRail);
    expect(
      find.descendant(of: rail, matching: find.byType(BackdropFilter)),
      findsNothing,
    );
    final glass = t.widget<HxGlass>(
      find.descendant(of: rail, matching: find.byType(HxGlass)).first,
    );
    expect(glass.fill, const Color(0xFFFFFFFF));
  });
}
