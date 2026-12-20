import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/workouts/presentation/widgets/workout_summary_chips.dart';

Widget _host(Widget child, {double width = 320, double textScale = 1}) {
  return MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
      child: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(width: width, child: child),
        ),
      ),
    ),
  );
}

Widget _row({int? kcal = 240, String duration = '1h 12m'}) {
  return Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      WorkoutIconChip(icon: '🏋️', onTap: () {}),
      if (caloriesChipLabel(kcal) case final label?)
        WorkoutSummaryChip(tinted: true, label: label),
      WorkoutSummaryChip(
        tinted: true,
        label: duration,
        trailingIcon: Icons.edit_outlined,
        onTap: () {},
      ),
    ],
  );
}

void main() {
  group('caloriesChipLabel', () {
    test('says nothing for no estimate or a zero one', () {
      expect(caloriesChipLabel(null), isNull);
      expect(caloriesChipLabel(0), isNull);
      expect(caloriesChipLabel(-5), isNull);
    });

    test('keeps the approximation sign for a real estimate', () {
      expect(caloriesChipLabel(240), '≈240 kcal');
    });
  });

  group('WorkoutSummaryChip row', () {
    testWidgets('a zero estimate leaves no calories chip', (tester) async {
      await tester.pumpWidget(_host(_row(kcal: 0)));
      expect(find.textContaining('kcal'), findsNothing);
      expect(find.text('1h 12m'), findsOneWidget);
    });

    testWidgets('a real estimate shows', (tester) async {
      await tester.pumpWidget(_host(_row()));
      expect(find.text('≈240 kcal'), findsOneWidget);
    });

    testWidgets('chips wrap onto a second line instead of overflowing', (
      tester,
    ) async {
      // 200px cannot hold all three on one line at a large font.
      await tester.pumpWidget(_host(_row(), width: 200, textScale: 1.6));
      expect(tester.takeException(), isNull);
      final kcal = tester.getTopLeft(find.text('≈240 kcal'));
      final duration = tester.getTopLeft(find.text('1h 12m'));
      expect(duration.dy, greaterThan(kcal.dy));
      for (final chip in tester.widgetList<WorkoutSummaryChip>(
        find.byType(WorkoutSummaryChip),
      )) {
        final box = tester.getRect(find.byWidget(chip));
        expect(box.right, lessThanOrEqualTo(200.0 + 0.01));
      }
    });

    testWidgets('one very long label shrinks rather than clipping the row', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          Wrap(children: [WorkoutSummaryChip(label: 'x' * 80, tinted: true)]),
          width: 150,
        ),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('WorkoutIconChip', () {
    testWidgets('draws the emoji big enough to read', (tester) async {
      await tester.pumpWidget(_host(_row()));
      final emoji = tester.widget<Text>(find.text('🏋️'));
      expect(emoji.style?.fontSize, greaterThanOrEqualTo(20));
    });

    testWidgets('is a labelled button and calls back on tap', (tester) async {
      final handle = tester.ensureSemantics();
      var taps = 0;
      await tester.pumpWidget(
        _host(WorkoutIconChip(icon: '🏃', onTap: () => taps++)),
      );
      expect(find.bySemanticsLabel('Change workout icon'), findsOneWidget);
      await tester.tap(find.text('🏃'));
      expect(taps, 1);
      handle.dispose();
    });
  });
}
