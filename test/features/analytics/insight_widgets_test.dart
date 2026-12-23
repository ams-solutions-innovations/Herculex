import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/analytics/domain/insights/confidence.dart';
import 'package:herculex/features/analytics/domain/insights/insight_note.dart';
import 'package:herculex/features/analytics/presentation/sheets/insight_explain_sheet.dart';
import 'package:herculex/features/analytics/presentation/widgets/insight_note_card.dart';

import '../../support/card_harness.dart';

InsightNote _note({
  Confidence confidence = Confidence.early,
  InsightArea area = InsightArea.sleep,
  bool bars = true,
  String? caveat,
}) => InsightNote(
  caveat: caveat,
  id: 'sleep-alcohol-deep',
  area: area,
  title: 'Alcohol → deep sleep',
  sentence: 'Your deep sleep was 18 min shorter on nights after alcohol.',
  confidence: confidence,
  evidence: '3 weeks, 4 nights after alcohol',
  rows: const [
    (label: 'After alcohol', value: '52 min'),
    (label: 'Other nights', value: '1h 10m'),
  ],
  bars: bars
      ? const [
          (label: 'After alcohol', value: 52, text: '52 min'),
          (label: 'Other nights', value: 70, text: '1h 10m'),
        ]
      : const [],
);

Future<void> _pump(
  WidgetTester t,
  Widget child, {
  Brightness brightness = Brightness.light,
  double textScale = 1,
  Size size = const Size(390, 844),
}) async {
  await t.runAsync(loadAppFonts);
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  final (old, oldDesign) = (AppColors.brightness, AppColors.design);
  AppColors.brightness = brightness;
  AppColors.design = HxDesign.sage;
  addTearDown(() {
    AppColors.brightness = old;
    AppColors.design = oldDesign;
  });
  await t.pumpWidget(
    MaterialApp(
      theme: AppTheme.buildTheme(
        brightness,
        AppColorTheme.classicBlue,
        HxDesign.sage,
      ),
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  );
  await t.pumpAndSettle();
}

Future<void> _openSheet(WidgetTester t) async {
  await t.ensureVisible(find.text('What does this mean?'));
  await t.tap(find.text('What does this mean?'));
  for (var i = 0; i < 4; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await t.pump(const Duration(milliseconds: 200));
  }
}

final _filled = find.byKey(const ValueKey('sure-dot-filled'));
final _empty = find.byKey(const ValueKey('sure-dot-empty'));

void main() {
  for (final b in Brightness.values) {
    final blocks = b == Brightness.dark ? HxBlocks.night : HxBlocks.day;

    testWidgets('the card sits on its area\'s tile and reads, $b', (t) async {
      for (final (area, fill) in [
        (InsightArea.sleep, blocks.sleep),
        (InsightArea.training, blocks.training),
        (InsightArea.food, blocks.food),
        (InsightArea.body, blocks.body),
      ]) {
        await _pump(
          t,
          InsightNoteCard(note: _note(area: area)),
          brightness: b,
        );
        final card = find.byType(InsightNoteCard);
        expect(wears(t, card, fill), isTrue, reason: area.name);
        expect(dimTexts(t, card, fill), isEmpty, reason: area.name);
      }
      expect(find.text('Alcohol → deep sleep'), findsOneWidget);
      expect(find.text('52 min'), findsOneWidget);
      expect(find.text('1h 10m'), findsOneWidget);
    });
  }

  testWidgets('the badge shows only on an early pattern', (t) async {
    await _pump(t, InsightNoteCard(note: _note()));
    expect(find.text('Early pattern'), findsOneWidget);

    await _pump(t, InsightNoteCard(note: _note(confidence: Confidence.solid)));
    expect(find.text('Early pattern'), findsNothing);
  });

  testWidgets('a note without bars draws none', (t) async {
    await _pump(t, InsightNoteCard(note: _note(bars: false)));
    expect(find.text('52 min'), findsNothing);
  });

  testWidgets('the button opens the sheet that explains it', (t) async {
    await _pump(t, InsightNoteCard(note: _note()));
    await _openSheet(t);

    expect(
      find.text('How sure: early pattern · 3 weeks, 4 nights after alcohol'),
      findsOneWidget,
    );
    expect(
      find.text('A link in your own data, not proof of cause.'),
      findsOneWidget,
    );
    expect(
      t.widget<HxDoodle>(find.byType(HxDoodle)).id,
      HxDoodleId.whatDoesThisMean,
    );
    expect(find.text('After alcohol'), findsWidgets);
    expect(_filled, findsNWidgets(2));
    expect(_empty, findsOneWidget);
    // Nothing to open without a chart.
    expect(find.text('Open chart'), findsNothing);
  });

  testWidgets('the sheet says when its numbers are estimates', (t) async {
    await _pump(
      t,
      InsightNoteCard(note: _note(caveat: 'Stage numbers are estimates.')),
    );
    await _openSheet(t);

    expect(find.text('Stage numbers are estimates.'), findsOneWidget);
  });

  testWidgets('a solid note fills all three dots', (t) async {
    await _pump(t, InsightNoteCard(note: _note(confidence: Confidence.solid)));
    await _openSheet(t);

    expect(_filled, findsNWidgets(3));
    expect(_empty, findsNothing);
  });

  testWidgets('Open chart closes the sheet and calls back', (t) async {
    var opened = 0;
    await _pump(
      t,
      Builder(
        builder: (context) => TextButton(
          onPressed: () =>
              showInsightExplain(context, _note(), onOpenChart: () => opened++),
          child: const Text('What does this mean?'),
        ),
      ),
    );
    await _openSheet(t);
    await t.ensureVisible(find.text('Open chart'));
    await t.tap(find.text('Open chart'));
    await t.pumpAndSettle();

    expect(opened, 1);
    expect(find.text('Open chart'), findsNothing);
  });

  testWidgets('at 360 px and text scale 2 nothing overflows', (t) async {
    await _pump(
      t,
      InsightNoteCard(note: _note()),
      textScale: 2,
      size: const Size(360, 640),
    );
    expect(t.takeException(), isNull);
    await _openSheet(t);
    expect(t.takeException(), isNull);
    await t.ensureVisible(
      find.text('A link in your own data, not proof of cause.'),
    );
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });
}
