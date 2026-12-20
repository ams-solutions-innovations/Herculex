// Stepping between days on the Sleep page: the cards slide in the swipe
// direction, stay still when the phone asks for no motion, and a way back to
// last night shows on earlier days.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/sleep_page_harness.dart';

/// How far to the side any card on the page currently sits.
double _offset(WidgetTester tester) {
  var widest = 0.0;
  for (final w in tester.widgetList<FractionalTranslation>(
    find.byType(FractionalTranslation),
  )) {
    final dx = w.translation.dx;
    if (dx.abs() > widest.abs()) widest = dx;
  }
  return widest;
}

void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  testWidgets('earlier dates have a shortcut back to last night', (
    tester,
  ) async {
    final container = await pumpSleepPage(tester, prefs: prefs);
    expect(find.text('Last night, Tue 8 to Wed 9 Dec'), findsOneWidget);
    expect(find.text('Today'), findsNothing);

    await tester.tap(find.byIcon(Icons.chevron_left_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Tuesday, Dec 8'), findsOneWidget);
    expect(find.text('Last night'), findsNothing);
    expect(find.text('Tonight'), findsNothing);
    expect(find.text('Today'), findsOneWidget);
    expect(container.read(selectedSleepDateProvider).day, 8);

    await tester.tap(find.text('Today'));
    await tester.pumpAndSettle();
    expect(find.text('Today'), findsNothing);
    expect(find.text('Last night, Tue 8 to Wed 9 Dec'), findsOneWidget);
    expect(container.read(selectedSleepDateProvider).day, 9);
  });

  testWidgets('the dated Today shortcut stays above the navigation on scroll', (
    tester,
  ) async {
    await pumpSleepPage(tester, prefs: prefs);
    tester.view.physicalSize = const Size(360, 640);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Previous night'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 75));
    expect(find.text('Last night, Tue 8 to Wed 9 Dec'), findsOneWidget);
    expect(find.text('Tuesday, Dec 8'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('Tue, Dec 8, 2026'), findsOneWidget);
    final today = find.widgetWithText(TextButton, 'Today');
    final before = tester.getCenter(today);
    expect(before.dy, lessThan(540));
    await tester.drag(
      find.byType(CustomScrollView).first,
      const Offset(0, -360),
    );
    await tester.pumpAndSettle();
    expect(tester.getCenter(today), before);
    await tester.tap(today);
    await tester.pumpAndSettle();
    expect(today, findsNothing);
  });

  testWidgets('cards slide in from the side the day came from', (tester) async {
    await pumpSleepPage(tester, prefs: prefs);
    expect(_offset(tester), 0);

    await tester.tap(find.byIcon(Icons.chevron_left_rounded));
    await tester.pump();
    expect(_offset(tester), lessThan(0));
    await tester.pumpAndSettle();
    expect(_offset(tester), 0);

    await tester.tap(find.byIcon(Icons.chevron_right_rounded));
    await tester.pump();
    expect(_offset(tester), greaterThan(0));
    await tester.pumpAndSettle();
    expect(_offset(tester), 0);
  });

  testWidgets('with Reduce Motion nothing slides', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(reduceMotion: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await pumpSleepPage(tester, prefs: prefs);

    await tester.tap(find.byIcon(Icons.chevron_left_rounded));
    await tester.pump();
    expect(_offset(tester), 0);
  });
}
