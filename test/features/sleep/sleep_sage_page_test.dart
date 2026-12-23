import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/components/glass_container.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/sleep/domain/sleep_card_layout.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_card_block.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_metric_bars_card.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_section_title.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_summary_card.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_timeline_card.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_training_meter_card.dart';

import '../../support/card_harness.dart';
import '../../support/sage_sleep_fixtures.dart';

/// The colour of the tile [card] sits on: its first decorated box.
Color? _tileOf(WidgetTester t, Finder card) {
  final glass = find.descendant(
    of: card,
    matching: find.byType(GlassContainer),
  );
  final box = t.widget<DecoratedBox>(
    find.descendant(of: glass.first, matching: find.byType(DecoratedBox)).first,
  );
  return (box.decoration as BoxDecoration).color;
}

List<String> _titles(WidgetTester t) => [
  for (final title in t.widgetList<SleepSectionTitle>(
    find.byType(SleepSectionTitle),
  ))
    title.text,
];

void main() {
  test('every sleep card has its area', () {
    const body = {
      SleepCard.hrv,
      SleepCard.heartRate,
      SleepCard.vitals,
      SleepCard.hrvTrend,
    };
    const training = {SleepCard.training, SleepCard.lifting};
    for (final card in SleepCard.values) {
      expect(
        sleepCardBlock(card),
        body.contains(card)
            ? HxBlock.body
            : training.contains(card)
            ? HxBlock.training
            : HxBlock.sleep,
        reason: card.name,
      );
    }
  });

  for (final b in Brightness.values) {
    final blocks = b == Brightness.dark ? HxBlocks.night : HxBlocks.day;

    testWidgets('sage sleep cards sit on their tiles, $b', (t) async {
      await t.runAsync(loadAppFonts);
      await pumpSageSleep(t, brightness: b);
      expect(t.takeException(), isNull);
      expect(_tileOf(t, find.byType(SleepSummaryCard)), blocks.sleep);
      expect(_tileOf(t, find.byType(SleepTimelineCard)), blocks.sleep);
      expect(_tileOf(t, find.byType(SleepMetricBarsCard).first), blocks.body);
      final meter = find.byType(SleepTrainingMeterCard);
      expect(_tileOf(t, meter), blocks.training);
      // The meter: the current step in ink, the others on the track, and
      // the squat figure beside the title.
      final hx = paletteOf(HxDesign.sage, b);
      final steps = [
        for (final box in boxFills(t, meter).skip(1)) box,
      ].where((c) => c == hx.onSurface || c.a < 0.2).toList();
      expect(steps.where((c) => c == hx.onSurface), hasLength(1));
      expect(
        steps.where((c) => c == hx.onSurface.withValues(alpha: 0.12)),
        hasLength(2),
      );
      expect(
        t
            .widget<HxDoodle>(
              find.descendant(of: meter, matching: find.byType(HxDoodle)),
            )
            .id,
        HxDoodleId.squatDay,
      );
    });

    testWidgets('a night with no record is still tinted, $b', (t) async {
      await pumpSageSleep(t, brightness: b, noNight: true);
      final empty = find.ancestor(
        of: find.text('No sleep recorded for this night.'),
        matching: find.byType(GlassContainer),
      );
      final box = t.widget<DecoratedBox>(
        find
            .descendant(of: empty.first, matching: find.byType(DecoratedBox))
            .first,
      );
      expect((box.decoration as BoxDecoration).color, blocks.sleep);
    });
  }

  final block = find.byKey(const ValueKey('sleep-date-block'));
  final strip = find.byKey(const ValueKey('sleep-week-strip'));

  Finder dayCell(String day) =>
      find.descendant(of: strip, matching: find.text(day));
  BoxDecoration cellOf(WidgetTester t, String day) =>
      t
              .widget<AnimatedContainer>(
                find.ancestor(
                  of: dayCell(day),
                  matching: find.byType(AnimatedContainer),
                ),
              )
              .decoration!
          as BoxDecoration;

  for (final b in Brightness.values) {
    testWidgets('date and week sit in one block, $b', (t) async {
      await t.runAsync(loadAppFonts);
      await pumpSageSleep(t, brightness: b, size: const Size(360, 9000));
      expect(t.takeException(), isNull);
      final hx = paletteOf(HxDesign.sage, b);
      expect(find.descendant(of: block, matching: strip), findsOneWidget);
      expect(
        find.descendant(
          of: block,
          matching: find.byKey(const ValueKey('sleep-open-calendar')),
        ),
        findsOneWidget,
      );
      final decoration =
          t.widget<Container>(block).decoration! as BoxDecoration;
      expect(
        decoration.color,
        b == Brightness.dark ? hx.surfaceVariant : hx.surfaceContainerLowest,
      );
      expect(decoration.border, isNull);
      // The block is the only surface: the date bar draws none of its own.
      expect(boxFills(t, block), isNot(contains(hx.outlineVariant)));

      final selected = cellOf(t, '9');
      expect(
        selected.color,
        (b == Brightness.dark ? HxBlocks.night : HxBlocks.day).sleep,
      );
      expect(selected.borderRadius, BorderRadius.circular(16));
      expect((selected.border! as Border).top.color.a, 0);
      expect(cellOf(t, '8').color, isNull);

      // A tap on a day still opens it.
      await t.tap(dayCell('8'));
      await t.pumpAndSettle();
      expect(cellOf(t, '8').color, isNotNull);
      expect(cellOf(t, '9').color, isNull);
    });
  }

  testWidgets('standard keeps the date bar and the week apart', (t) async {
    await pumpSageSleep(t, design: HxDesign.standard);
    expect(block, findsNothing);
    expect(strip, findsOneWidget);
  });

  testWidgets('sage keeps every card in its place', (t) async {
    await pumpSageSleep(t, design: HxDesign.standard);
    final standard = _titles(t);
    await pumpSageSleep(t);
    expect(_titles(t), standard);
  });

  testWidgets('standard sleep has no tile colour', (t) async {
    await pumpSageSleep(t, design: HxDesign.standard);
    final tints = {...HxBlocks.day.tileColours};
    final used = {...boxFills(t, find.byType(Scaffold).first)};
    expect(used.intersection(tints), isEmpty);
    expect(
      find.descendant(
        of: find.byType(SleepTrainingMeterCard),
        matching: find.byType(HxDoodle),
      ),
      findsNothing,
    );
  });
}

extension on HxBlocks {
  List<Color> get tileColours => [sleep, training, food, body, sand];
}
