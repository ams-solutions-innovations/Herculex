// HxReveal plays once on arrival, finishes inside the plan's 1.5 s, and shows
// the end state at once when the phone asks for no motion.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/components/hx_reveal.dart';

/// The `t` the reveal last handed to its builder.
double? _lastT;

Widget _host({bool disableAnimations = false, Duration? delay}) => MediaQuery(
  data: MediaQueryData(disableAnimations: disableAnimations),
  child: Directionality(
    textDirection: TextDirection.ltr,
    child: HxReveal(
      delay: delay ?? Duration.zero,
      builder: (context, t, _) {
        _lastT = t;
        return const SizedBox();
      },
    ),
  ),
);

void main() {
  setUp(() => _lastT = null);

  testWidgets('starts at 0 and ends at 1', (tester) async {
    await tester.pumpWidget(_host());
    expect(_lastT, 0);
    await tester.pumpAndSettle();
    expect(_lastT, 1);
  });

  testWidgets('a delay holds the start back', (tester) async {
    await tester.pumpWidget(_host(delay: const Duration(milliseconds: 400)));
    await tester.pump(const Duration(milliseconds: 300));
    expect(_lastT, 0);
    await tester.pumpAndSettle();
    expect(_lastT, 1);
  });

  testWidgets('finishes within 1.5 seconds', (tester) async {
    await tester.pumpWidget(_host());
    await tester.pump();
    await tester.pump(HxReveal.longest);
    expect(_lastT, 1);
  });

  testWidgets('reduced motion shows the end state on the first frame', (
    tester,
  ) async {
    await tester.pumpWidget(_host(disableAnimations: true));
    expect(_lastT, 1);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('iOS Reduce Motion shows the end state on the first frame', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(reduceMotion: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(_host());
    expect(_lastT, 1);
    expect(tester.hasRunningAnimations, isFalse);
  });
}
