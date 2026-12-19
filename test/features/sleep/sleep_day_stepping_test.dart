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
    expect(find.text('Back to last night'), findsNothing);

    await tester.tap(find.byIcon(Icons.chevron_left_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Tuesday, Dec 8'), findsOneWidget);
    expect(find.text('Last night'), findsNothing);
    expect(find.text('Tonight'), findsNothing);
    expect(find.text('Back to last night'), findsOneWidget);
    expect(container.read(selectedSleepDateProvider).day, 8);

    await tester.tap(find.text('Back to last night'));
    await tester.pumpAndSettle();
    expect(find.text('Back to last night'), findsNothing);
    expect(find.text('Last night, Tue 8 to Wed 9 Dec'), findsOneWidget);
    expect(container.read(selectedSleepDateProvider).day, 9);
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
