import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/components/app_bottom_sheet.dart';
import 'package:herculex/design_system/components/hx_sheet.dart';
import 'package:herculex/design_system/theme/app_theme.dart';

/// A sheet's body runs to the sheet's real bottom edge. A SafeArea around the
/// whole column used to stop the scroll view at the home-indicator line, which
/// cut the last card in a razor edge above an empty strip of sheet.
void main() {
  const inset = 34.0;
  const screen = Size(400, 800);

  Future<void> pumpSheet(WidgetTester tester, Widget sheet) async {
    tester.view
      ..physicalSize = screen
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: MediaQuery(
          data: const MediaQueryData(
            size: screen,
            padding: EdgeInsets.only(bottom: inset),
            viewPadding: EdgeInsets.only(bottom: inset),
          ),
          child: Scaffold(
            body: Align(alignment: Alignment.bottomCenter, child: sheet),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  const lastKey = ValueKey('last-card');
  Widget tall() => Column(
    children: [
      for (var i = 0; i < 30; i++)
        const SizedBox(height: 60, child: Text('row')),
      const SizedBox(key: lastKey, height: 60, child: Text('last')),
    ],
  );

  void expectReachesEdgeAndClearsIndicator(WidgetTester tester) {
    final sheet = tester.getRect(find.byType(DraggableScrollableSheet));
    final viewport = tester.getRect(find.byType(SingleChildScrollView));
    // The scroll area runs to the bottom of the sheet, not to a line above it.
    expect(viewport.bottom, closeTo(sheet.bottom, 0.5));
    expect(sheet.bottom, closeTo(screen.height, 0.5));
  }

  testWidgets('HxSheet scrolls to the bottom edge and clears the indicator', (
    tester,
  ) async {
    await pumpSheet(tester, HxSheet(initialSize: 0.9, child: tall()));
    expectReachesEdgeAndClearsIndicator(tester);

    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -5000),
    );
    await tester.pumpAndSettle();
    final last = tester.getRect(find.byKey(lastKey));
    expect(last.bottom, lessThanOrEqualTo(screen.height - inset));
  });

  testWidgets('AppBottomSheet scrolls to the bottom edge and clears it', (
    tester,
  ) async {
    await pumpSheet(tester, AppBottomSheet(initialSize: 0.9, child: tall()));
    expectReachesEdgeAndClearsIndicator(tester);

    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -5000),
    );
    await tester.pumpAndSettle();
    final last = tester.getRect(find.byKey(lastKey));
    expect(last.bottom, lessThanOrEqualTo(screen.height - inset));
  });

  testWidgets('a pinned action sits clear of the indicator', (tester) async {
    await pumpSheet(
      tester,
      HxSheet(
        initialSize: 0.9,
        pinnedBottom: const SizedBox(key: ValueKey('pinned'), height: 48),
        child: tall(),
      ),
    );
    expect(
      tester.getRect(find.byKey(const ValueKey('pinned'))).bottom,
      lessThanOrEqualTo(screen.height - inset),
    );
  });
}
