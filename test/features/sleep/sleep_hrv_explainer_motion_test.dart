// The HRV explainer draws its heartbeat line once, inside the plan's 1.5 s,
// and shows it complete at once with Reduce Motion on.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_hrv_explainer.dart';

Widget _host({bool reduceMotion = false}) => MediaQuery(
  data: MediaQueryData(disableAnimations: reduceMotion),
  child: const MaterialApp(
    home: Scaffold(body: SingleChildScrollView(child: SleepHrvExplainer())),
  ),
);

void main() {
  testWidgets('the line draws itself and is done inside 1.5 seconds', (
    tester,
  ) async {
    await tester.pumpWidget(_host());
    expect(tester.hasRunningAnimations, isTrue);

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1500));
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('with Reduce Motion the line is there on the first frame', (
    tester,
  ) async {
    await tester.pumpWidget(_host(reduceMotion: true));
    expect(tester.hasRunningAnimations, isFalse);
    expect(find.text('What is HRV?'), findsOneWidget);
  });
}
