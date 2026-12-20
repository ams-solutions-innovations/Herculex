import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/workout_report/domain/workout_report.dart';
import 'package:herculex/features/workout_report/presentation/report_context_sheet.dart';

void main() {
  late ReportContext? saved;

  Future<void> open(
    WidgetTester tester, {
    required bool showReason,
    ReportContext initial = const ReportContext(),
    Size size = const Size(390, 844),
  }) async {
    saved = null;
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => saved = await showReportContextSheet(
                context,
                initial,
                showReason: showReason,
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  Future<void> submit(WidgetTester tester) async {
    await tester.ensureVisible(find.text('Update report'));
    await tester.tap(find.text('Update report'));
    await tester.pumpAndSettle();
  }

  testWidgets('has no Unknown option and nothing is preselected', (
    tester,
  ) async {
    await open(tester, showReason: true);

    expect(find.text('Unknown'), findsNothing);
    await submit(tester);

    expect(saved!.reason, isNull);
    expect(saved!.ateBefore, isNull);
    expect(saved!.stressed, isNull);
    expect(saved!.unusualFatigue, isNull);
    expect(saved!.pain, isNull);
    expect(saved!.techniqueChanged, isNull);
  });

  testWidgets('the reason question appears only for a changed workout', (
    tester,
  ) async {
    await open(tester, showReason: false);
    expect(find.text('Why did you change the workout?'), findsNothing);
    expect(find.text('Equipment'), findsNothing);
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();

    await open(tester, showReason: true);
    expect(find.text('Why did you change the workout?'), findsOneWidget);
    expect(find.text('Equipment'), findsOneWidget);
  });

  testWidgets('a reason saved earlier survives when the question is hidden', (
    tester,
  ) async {
    await open(
      tester,
      showReason: false,
      initial: const ReportContext(reason: ReportReason.time),
    );
    await submit(tester);
    expect(saved!.reason, ReportReason.time);
  });

  testWidgets('Yes and No pick an answer; tapping it again takes it back', (
    tester,
  ) async {
    await open(tester, showReason: false);

    for (final answer in [
      find.text('Yes').first,
      find.text('No').at(1),
      find.text('No').at(2),
      find.text('No').at(2),
    ]) {
      await tester.tap(answer);
      await tester.pump(); // rebuild before the next tap reads the new state
    }
    await submit(tester);

    expect(saved!.ateBefore, isTrue);
    expect(saved!.stressed, isFalse);
    expect(saved!.unusualFatigue, isNull);
  });

  testWidgets('reasons sit in two even columns and every card fits', (
    tester,
  ) async {
    await open(tester, showReason: true, size: const Size(320, 568));

    final time = tester.getRect(find.text('Time'));
    final fatigue = tester.getRect(find.text('Fatigue'));
    expect(fatigue.left, greaterThan(time.right));
    expect(tester.getTopLeft(find.text('Pain')).dx, time.left);

    // Every answer card stays inside the sheet's right edge, and the last one
    // can be scrolled fully into view above the bottom of the screen.
    final lastCard = find.text('Did technique or range of motion change?');
    await tester.ensureVisible(lastCard);
    await tester.pumpAndSettle();
    final rightEdge = tester.getTopRight(find.byType(SingleChildScrollView)).dx;
    for (final yes in find.text('Yes').evaluate()) {
      final box = tester.getRect(find.byWidget(yes.widget));
      expect(box.right, lessThanOrEqualTo(rightEdge));
    }
    expect(tester.getBottomLeft(find.text('Update report')).dy, lessThan(568));
    expect(tester.takeException(), isNull);
  });
}
