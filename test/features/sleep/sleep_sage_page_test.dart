import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/components/glass_container.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/sleep/application/sleep_page_providers.dart';
import 'package:herculex/features/sleep/domain/night_heart_series.dart';
import 'package:herculex/features/sleep/domain/sleep_card_layout.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_bedtime_chart.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_card_block.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_chip.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_metric_bars_card.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_patterns_card.dart';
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

  final plate = find.byKey(const ValueKey('hx-plate'));
  Finder plated(Finder inside) => find.ancestor(of: inside, matching: plate);
  final scrubArea = find.byKey(const ValueKey('sleep-timeline-scrub'));
  Finder paintIn(Type card) => find.descendant(
    of: find.byType(card),
    matching: find.byType(CustomPaint),
  );

  for (final b in Brightness.values) {
    testWidgets('both charts sit on inset plates, $b', (t) async {
      await t.runAsync(loadAppFonts);
      await pumpSageSleep(
        t,
        brightness: b,
        size: const Size(360, 9000),
        overrides: [
          nightHeartRateProvider((
            from: sageRecord.bedtime!,
            to: sageRecord.wakeTime!,
          )).overrideWith((ref) async => NightHeartSeries(const [])),
        ],
      );
      expect(t.takeException(), isNull);
      final context = t.element(find.byType(SleepTimelineCard));

      // The lanes with their times, and the bars with their days.
      expect(plated(scrubArea), findsOneWidget);
      expect(plated(find.text('23:00')), findsWidgets);
      expect(plated(paintIn(SleepBedtimeChart)), findsOneWidget);
      expect(plated(find.text('Tu')), findsWidgets);
      final decoration =
          t.widget<Container>(plate.first).decoration! as BoxDecoration;
      expect(decoration.color, context.hxPlate);
      expect(decoration.borderRadius, BorderRadius.circular(18));
      expect(
        t.widget<Container>(plate.first).padding,
        const EdgeInsets.all(12),
      );

      // Scrubbing still reads the stretch under the finger: 105 minutes in.
      final box = t.getRect(scrubArea);
      final finger = await t.startGesture(
        Offset(box.left + 44 + (box.width - 44) * 105 / 480, box.center.dy),
      );
      await t.pump(const Duration(milliseconds: 200));
      expect(find.textContaining('00:45 · Deep'), findsOneWidget);
      await finger.up();
      await t.pumpAndSettle();
    });

    testWidgets('no coloured text washes out on a tile, $b', (t) async {
      await t.runAsync(loadAppFonts);
      await pumpSageSleep(t, brightness: b, size: const Size(360, 9000));
      final tiles = find.byType(GlassContainer);
      final count = tiles.evaluate().length;
      expect(count, greaterThan(5));
      for (var i = 0; i < count; i++) {
        final tile = tiles.at(i);
        final fill =
            (t
                        .widget<DecoratedBox>(
                          find
                              .descendant(
                                of: tile,
                                matching: find.byType(DecoratedBox),
                              )
                              .first,
                        )
                        .decoration
                    as BoxDecoration)
                .color!;
        // The note numbers sit on their own ink dot, not on the tile.
        expect(
          dimTexts(t, tile, fill, skip: {'1', '2', '3'}),
          isEmpty,
          reason: 'tile $i',
        );
      }
      for (var i = 0; i < plate.evaluate().length; i++) {
        final box = t.widget<Container>(plate.at(i));
        expect(
          dimTexts(t, plate.at(i), (box.decoration! as BoxDecoration).color!),
          isEmpty,
          reason: 'plate $i',
        );
      }
    });
  }

  testWidgets('standard draws no plate', (t) async {
    await pumpSageSleep(t, design: HxDesign.standard);
    expect(scrubArea, findsOneWidget);
    expect(plate, findsNothing);
  });

  testWidgets('a week with no bedtimes keeps its sentence off a plate', (
    t,
  ) async {
    await pumpCard(
      t,
      SleepBedtimeChart(
        nights: [
          for (var i = 0; i < 7; i++)
            (
              day: DateTime(2026, 12, 3 + i),
              bedtime: null,
              wake: null,
              segments: const [],
            ),
        ],
        use24h: true,
      ),
    );
    expect(find.text('No bedtimes were recorded this week.'), findsOneWidget);
    expect(plate, findsNothing);
  });

  for (final design in HxDesign.values) {
    testWidgets('an unpicked evening chip is outlined, ${design.name}', (
      t,
    ) async {
      await pumpSageSleep(t, design: design);
      final chip = find.widgetWithText(SleepChip, 'Alcohol');
      final box = t.widget<Container>(
        find.descendant(of: chip, matching: find.byType(Container)),
      );
      final side = ((box.decoration! as BoxDecoration).border! as Border).top;
      final context = t.element(chip);
      // The hairline is lost on a tile, so a tinted design uses the track.
      expect(
        side.color,
        design.isSimplified
            ? context.hxTrack
            : context.hx.outlineVariant.withValues(alpha: 0.6),
      );
    });
  }

  for (final b in Brightness.values) {
    testWidgets('the pattern badge reads on its own pill, $b', (t) async {
      await pumpSageSleep(t, brightness: b);
      final badge = find.descendant(
        of: find.byType(SleepPatternsCard),
        matching: find.text('Solid'),
      );
      final pill = t.widget<Container>(
        find.ancestor(of: badge, matching: find.byType(Container)).first,
      );
      final tile = (b == Brightness.dark ? HxBlocks.night : HxBlocks.day).sleep;
      final ground = Color.alphaBlend(
        (pill.decoration! as BoxDecoration).color!,
        tile,
      );
      expect(
        contrastOf(t.widget<Text>(badge).style!.color!, ground),
        greaterThanOrEqualTo(4.5),
      );
    });
  }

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
