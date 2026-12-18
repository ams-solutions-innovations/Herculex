// The range dot slides into place; a value outside the usual range overshoots
// and settles while turning orange; Reduce Motion shows it in place at once.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_vitals_card.dart';

const _orange = Color(0xFFFF8800);

Widget _bar({
  required double value,
  Color? dotColor,
  bool reduceMotion = false,
}) => MediaQuery(
  data: MediaQueryData(disableAnimations: reduceMotion),
  child: MaterialApp(
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: 300,
          child: SleepRangeBar(
            value: value,
            low: 40,
            high: 60,
            dotColor: dotColor,
          ),
        ),
      ),
    ),
  ),
);

/// How far the dot sits from its place, in logical pixels: negative while it
/// is still short of it, positive while it overshoots.
double _offset(WidgetTester tester) {
  final transform = tester.widget<Transform>(
    find.descendant(
      of: find.byType(SleepRangeBar),
      matching: find.byType(Transform),
    ),
  );
  return transform.transform.getTranslation().x;
}

double _orangeness(WidgetTester tester) => tester
    .widget<Opacity>(
      find.descendant(
        of: find.byType(SleepRangeBar),
        matching: find.byType(Opacity),
      ),
    )
    .opacity;

void main() {
  testWidgets('a value in range slides in from the start and stops', (
    tester,
  ) async {
    await tester.pumpWidget(_bar(value: 50));
    expect(_offset(tester), lessThan(0));

    var farthest = _offset(tester);
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 40));
      // Never past its place: it does not overshoot.
      expect(_offset(tester), lessThanOrEqualTo(0));
      farthest = farthest < _offset(tester) ? _offset(tester) : farthest;
    }
    expect(_offset(tester), 0);
  });

  testWidgets('a value out of range overshoots, settles and turns orange', (
    tester,
  ) async {
    await tester.pumpWidget(_bar(value: 75, dotColor: _orange));
    expect(_orangeness(tester), 0);

    var overshot = false;
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 40));
      if (_offset(tester) > 0.5) overshot = true;
    }
    expect(overshot, isTrue);
    expect(_offset(tester), closeTo(0, 1e-9));
    expect(_orangeness(tester), 1);
  });

  testWidgets('it settles within the plan\'s 1.5 seconds', (tester) async {
    await tester.pumpWidget(_bar(value: 75, dotColor: _orange));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1500));
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('with Reduce Motion the dot is in place on the first frame', (
    tester,
  ) async {
    await tester.pumpWidget(
      _bar(value: 75, dotColor: _orange, reduceMotion: true),
    );
    expect(_offset(tester), 0);
    expect(_orangeness(tester), 1);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('a new value slides from where the dot was, not from the start', (
    tester,
  ) async {
    await tester.pumpWidget(_bar(value: 50));
    await tester.pumpAndSettle();

    await tester.pumpWidget(_bar(value: 55));
    await tester.pump();
    // A few pixels of travel, nowhere near the whole track.
    expect(_offset(tester).abs(), lessThan(60));
    await tester.pumpAndSettle();
    expect(_offset(tester), 0);
  });
}
