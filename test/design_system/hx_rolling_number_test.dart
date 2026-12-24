import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/components/hx_rolling_number.dart';
import 'package:herculex/design_system/motion/hx_motion_scope.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

Future<void> _pump(
  WidgetTester tester,
  String text, {
  HxDesign design = HxDesign.sage,
  bool calm = false,
  double? width,
}) => tester.pumpWidget(
  MaterialApp(
    theme: AppTheme.buildTheme(
      Brightness.light,
      AppColorTheme.classicBlue,
      design,
    ),
    builder: (context, child) => HxMotionScope(calm: calm, child: child!),
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: width ?? 300,
          child: Align(child: HxRollingNumber(text)),
        ),
      ),
    ),
  ),
);

/// The digits on the move.
final _rolling = find.byWidgetPredicate((w) {
  final key = w.key;
  return key is ValueKey<String> && key.value.startsWith('hx-roll-');
});

Future<void> _change(WidgetTester tester, String text) async {
  await _pump(tester, text);
  // The first tick of the roll.
  await tester.pump();
}

void main() {
  testWidgets('no roll on the first build', (tester) async {
    await _pump(tester, '1,240');
    expect(_rolling, findsNothing);
    expect(find.text('1,240'), findsOneWidget);
  });

  testWidgets('only the changed digits roll, and they settle at 520 ms', (
    tester,
  ) async {
    await _pump(tester, '1,240');
    await _change(tester, '1,060');

    // Of 1,240 → 1,060 only the hundreds and the tens differ.
    expect(_rolling, findsNWidgets(2));
    await tester.pump(const Duration(milliseconds: 519));
    expect(_rolling, findsNWidgets(2));
    await tester.pump(const Duration(milliseconds: 2));
    expect(_rolling, findsNothing);
    expect(find.text('1,060'), findsOneWidget);
  });

  testWidgets('dropping the separator does not overflow', (tester) async {
    await _pump(tester, '1,000', width: 120);
    await _change(tester, '999');
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
    }
    expect(find.text('999'), findsOneWidget);
  });

  testWidgets('a change mid-roll ends on the newest value', (tester) async {
    await _pump(tester, '1,240');
    await _change(tester, '1,060');
    await tester.pump(const Duration(milliseconds: 200));
    await _change(tester, '980');
    await tester.pumpAndSettle();
    expect(find.text('980'), findsOneWidget);
    expect(find.text('1,060'), findsNothing);
  });

  testWidgets('a screen reader hears the number, not the digits', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, '1,240');
    await _change(tester, '1,060');
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.bySemanticsLabel('1,060'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^\d$')), findsNothing);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('1,060'), findsOneWidget);
    semantics.dispose();
  });

  for (final (name, design, calm) in [
    ('Calm motion', HxDesign.sage, true),
    ('Standard', HxDesign.standard, false),
  ]) {
    testWidgets('$name shows the new value at once', (tester) async {
      await _pump(tester, '1,240', design: design, calm: calm);
      await _pump(tester, '1,060', design: design, calm: calm);
      await tester.pump();
      expect(_rolling, findsNothing);
      expect(find.text('1,060'), findsOneWidget);
    });
  }
}
