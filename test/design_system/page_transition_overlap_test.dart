import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/theme/colors.dart';

/// P4 / problem 2 — reproduction (investigation, 2026-12-01).
///
/// Founder: "when swiping between screens, the previous screen's text shows
/// through". The app paints its background once, in `MaterialApp.builder`
/// (`app.dart`), *outside* the navigator; every route's Scaffold is
/// transparent (`app_theme.dart` scaffoldBackgroundColor, and
/// `HxScreenShell`). During a Cupertino push, pop or back-swipe both routes
/// are painted, so wherever they overlap the old page is visible through the
/// new one.
///
/// The old page here is solid red to stand for its text and cards; a pixel
/// that the new page covers must not be red.
void main() {
  const oldPageKey = Key('old-page');
  final boundaryKey = GlobalKey();
  final navigatorKey = GlobalKey<NavigatorState>();

  Future<void> pumpApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundaryKey,
        child: MaterialApp(
          navigatorKey: navigatorKey,
          theme: AppTheme.darkTheme,
          // Same shape as HerculexApp: the only background sits outside the
          // navigator.
          builder: (context, child) => Container(
            decoration: BoxDecoration(gradient: AppColors.backgroundGradient),
            child: child,
          ),
          home: const Scaffold(
            body: SizedBox.expand(
              key: oldPageKey,
              child: ColoredBox(color: Color(0xFFFF0000)),
            ),
          ),
        ),
      ),
    );
  }

  void pushShell() => navigatorKey.currentState!.push(
    MaterialPageRoute<void>(
      builder: (_) => const HxScreenShell(
        title: 'Dream Physique',
        children: [SizedBox(height: 40)],
      ),
    ),
  );

  /// RGBA of the composited frame at [x], [y].
  Future<(int, int, int)> pixelAt(
    WidgetTester tester,
    double x,
    double y,
  ) async {
    final boundary =
        boundaryKey.currentContext!.findRenderObject()!
            as RenderRepaintBoundary;
    final bytes = await tester.runAsync(() async {
      final image = await boundary.toImage();
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      final width = image.width;
      image.dispose();
      return (data!, width);
    });
    final (data, width) = bytes!;
    final o = (y.round() * width + x.round()) * 4;
    return (data.getUint8(o), data.getUint8(o + 1), data.getUint8(o + 2));
  }

  bool isRed((int, int, int) p) => p.$1 > 180 && p.$2 < 80 && p.$3 < 80;

  /// A point both pages cover right now: right of the new page's leading
  /// edge, left of the old page's (parallax-shifted) trailing edge.
  double overlapX(WidgetTester tester) {
    final newLeft = tester.getTopLeft(find.byType(HxScreenShell)).dx;
    final oldRight = tester.getTopRight(find.byKey(oldPageKey)).dx;
    expect(newLeft, lessThan(oldRight), reason: 'pages must overlap here');
    return (newLeft + oldRight) / 2;
  }

  testWidgets('mid push: the old page does not show through the new one', (
    tester,
  ) async {
    await pumpApp(tester);
    pushShell();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    final p = await pixelAt(tester, overlapX(tester), 600);
    expect(
      isRed(p),
      isFalse,
      reason: 'old page visible through the incoming page, pixel $p',
    );
  });

  testWidgets(
    'mid back-swipe: the old page does not show through the top one',
    (tester) async {
      await pumpApp(tester);
      pushShell();
      await tester.pumpAndSettle();

      final gesture = await tester.startGesture(const Offset(5, 500));
      await gesture.moveBy(const Offset(60, 0));
      await tester.pump();
      await gesture.moveBy(const Offset(120, 0));
      await tester.pump();

      final p = await pixelAt(tester, overlapX(tester), 600);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(
        isRed(p),
        isFalse,
        reason: 'previous page visible through the swiped page, pixel $p',
      );
    },
  );

  testWidgets('settled: the old page is no longer painted (control)', (
    tester,
  ) async {
    await pumpApp(tester);
    pushShell();
    await tester.pumpAndSettle();
    expect(isRed(await pixelAt(tester, 300, 600)), isFalse);
  });
}
