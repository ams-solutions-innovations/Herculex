import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/dashboard/application/dashboard_providers.dart';
import 'package:herculex/features/dashboard/presentation/dashboard_widgets.dart';
import 'package:herculex/features/nutrition/application/nutrition_providers.dart';
import 'package:herculex/features/nutrition/domain/daily_totals.dart';
import 'package:herculex/features/nutrition/domain/macro_targets.dart';
import 'package:herculex/features/physique/application/goal_target_provider.dart';
import 'package:intl/intl.dart';

import '../../support/card_harness.dart';

const _macros = SizedBox(
  width: 312,
  child: LiveMacrosGrid(
    totals: DailyTotals(kcal: 1200, proteinG: 80, carbsG: 100, fatG: 40),
    targets: MacroTargets(kcal: 2200, proteinG: 160, carbsG: 220, fatG: 70),
  ),
);

List<Override> _remaining(RemainingCalories? r) => [
  remainingCaloriesProvider.overrideWith((ref) => r),
];
const _left = RemainingCalories(goal: 2200, food: 1200, exercise: 150);
const _over = RemainingCalories(goal: 2000, food: 2400, exercise: 0);

final _trends = [
  nutritionHistoryProvider.overrideWith((ref) {
    final now = DateTime.now();
    return Stream.value({
      for (var i = 0; i < 7; i++)
        DateFormat('yyyy-MM-dd').format(now.addDays(-i)): DailyTotals(
          kcal: 2000.0 + i * 50,
        ),
    });
  }),
  averageWeeklyCaloriesProvider.overrideWith((ref) => 2150),
  effectiveTargetsProvider.overrideWith((ref, date) async => null),
  baselineTargetsProvider.overrideWith((ref) => null),
  goalTargetProvider.overrideWith((ref) => GoalTarget.none),
  bodyweightHistoryProvider.overrideWith(
    (ref) => Stream.value([
      for (var i = 0; i < 5; i++)
        BodyMeasurementData(
          id: i,
          dateIso: '2026-12-1$i',
          metric: 'bodyweight',
          value: 80.0 + i / 10,
        ),
    ]),
  ),
];

final Finder _card = find.byType(HxCard);

Color _textColour(WidgetTester t, String text) =>
    t.widget<Text>(find.text(text)).style!.color!;

void main() {
  for (final b in Brightness.values) {
    final blocks = b == Brightness.dark ? HxBlocks.night : HxBlocks.day;
    final hx = paletteOf(HxDesign.sage, b);

    testWidgets('food cards wear the food tile, $b', (t) async {
      await pumpCard(t, _macros, brightness: b);
      final tiles = t.widgetList<HxStatTile>(find.byType(HxStatTile));
      expect(tiles, hasLength(4));
      expect(tiles.map((x) => x.fill), everyElement(blocks.food));

      await pumpCard(t, const QuickScanWidget(), brightness: b);
      expect(wears(t, _card, blocks.food), isTrue);
      expect(find.byType(HxDoodle), findsOneWidget);
      expect(find.byIcon(Icons.qr_code_scanner), findsNothing);
      expect(dimTexts(t, _card, blocks.food), isEmpty);
    });

    testWidgets('trend cards wear their area and keep the line, $b', (t) async {
      for (final (card, fill, line) in [
        (const CalorieTrendPreviewCard(), blocks.food, hx.domainNutrition),
        (const BodyweightTrendPreviewCard(), blocks.body, hx.domainRecovery),
      ]) {
        await pumpCard(t, card, overrides: _trends, brightness: b);
        expect(wears(t, _card, fill), isTrue);
        expect(find.byType(HxDoodle), findsOneWidget);
        final chart = t.widget<LineChart>(find.byType(LineChart));
        expect(chart.data.lineBarsData.single.color, line);
      }
    });

    testWidgets('remaining calories wears the food tile, $b', (t) async {
      final track = hx.onSurface.withValues(alpha: 0.12);
      for (final width in [halfCardWidth, 312.0]) {
        await pumpCard(
          t,
          const RemainingCaloriesCard(),
          overrides: _remaining(_left),
          brightness: b,
          width: width,
        );
        expect(wears(t, _card, blocks.food), isTrue);
        final number = t.widget<Text>(find.text('1150')).style!;
        expect(number.color, hx.onSurface);
        expect(
          number.fontSize,
          Theme.of(t.element(_card)).textTheme.headlineLarge!.fontSize,
        );
        final bar = t.widget<LinearProgressIndicator>(
          find.byType(LinearProgressIndicator),
        );
        expect(bar.valueColor!.value, hx.primary);
        expect(bar.backgroundColor, track);
        expect(bar.minHeight, width == halfCardWidth ? 6 : 10);
        expect(dimTexts(t, _card, blocks.food), isEmpty, reason: '$width');

        await pumpCard(
          t,
          const RemainingCaloriesCard(),
          overrides: _remaining(_over),
          brightness: b,
          width: width,
        );
        expect(dimTexts(t, _card, blocks.food), isEmpty, reason: 'over $width');
        final over = t.widget<LinearProgressIndicator>(
          find.byType(LinearProgressIndicator),
        );
        expect(over.valueColor!.value, _textColour(t, '400'));

        await pumpCard(
          t,
          const RemainingCaloriesCard(),
          overrides: _remaining(null),
          brightness: b,
          width: width,
        );
        expect(wears(t, _card, blocks.food), isTrue);
        expect(dimTexts(t, _card, blocks.food), isEmpty, reason: 'no goal');
      }
    });

    testWidgets('standard food cards are not tinted, $b', (t) async {
      Future<void> pump(Widget w, List<Override> o) => pumpCard(
        t,
        w,
        overrides: o,
        design: HxDesign.standard,
        brightness: b,
      );
      await pump(_macros, const []);
      expect(
        t.widgetList<HxStatTile>(find.byType(HxStatTile)).map((x) => x.fill),
        everyElement(isNull),
      );
      for (final (card, overrides) in [
        (const QuickScanWidget(), <Override>[]),
        (const CalorieTrendPreviewCard(), _trends),
        (const BodyweightTrendPreviewCard(), _trends),
        (const RemainingCaloriesCard(), _remaining(_left)),
      ]) {
        await pump(card, overrides);
        expect(t.widget<HxCard>(_card).fill, isNull);
        expect(t.widget<HxCard>(_card).accent, isNotNull);
        expect(find.byType(HxDoodle), findsNothing);
      }
      expect(
        _textColour(t, '150'),
        b == Brightness.dark
            ? const Color(0xFF30D158)
            : const Color(0xFF34C759),
      );
      await pump(const RemainingCaloriesCard(), _remaining(_over));
      expect(_textColour(t, '400'), Colors.redAccent);
    });
  }

  // Only the calories card turned green; the calendar stays a plain card.
  testWidgets('the workout calendar keeps the white card', (t) async {
    await pumpCard(
      t,
      const WorkoutCalendarCard(),
      overrides: [
        weekCalendarSummaryProvider.overrideWith(
          (ref, date) => const AsyncLoading(),
        ),
      ],
    );
    final card = t.widget<HxCard>(_card.first);
    expect(card.fill, isNull);
    expect(
      wears(
        t,
        _card.first,
        paletteOf(HxDesign.sage, Brightness.light).surfaceContainerLowest,
      ),
      isTrue,
    );
  });

  testWidgets('without a goal the card still says so', (t) async {
    for (final width in [halfCardWidth, 312.0]) {
      await pumpCard(
        t,
        const RemainingCaloriesCard(),
        overrides: _remaining(null),
        width: width,
      );
      expect(find.text('Set a goal'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);
    }
  });

  // A FittedBox never overflows, so check the size the text is painted at.
  testWidgets('half-width trend cards stay readable', (t) async {
    double painted(String text) {
      final box = t.renderObject<RenderBox>(find.text(text));
      final scale =
          (box.localToGlobal(const Offset(100, 0)) -
                  box.localToGlobal(Offset.zero))
              .dx /
          100;
      return t.widget<Text>(find.text(text)).style!.fontSize! * scale;
    }

    for (final (card, value, label) in [
      (
        const CalorieTrendPreviewCard(),
        '2150 kcal/day',
        'AVG. DAILY INTAKE · 7D',
      ),
      (const BodyweightTrendPreviewCard(), '80.4 kg', 'BODYWEIGHT'),
    ]) {
      Future<(double, double)> sizes(HxDesign design) async {
        await pumpCard(
          t,
          card,
          overrides: _trends,
          width: halfCardWidth,
          design: design,
        );
        return (painted(value), painted(label));
      }

      final standard = await sizes(HxDesign.standard);
      final sage = await sizes(HxDesign.sage);
      expect(find.byType(HxDoodle), findsOneWidget);
      expect(sage.$1, greaterThanOrEqualTo(standard.$1), reason: value);
      expect(sage.$2, greaterThanOrEqualTo(standard.$2), reason: label);
    }
  });

  testWidgets('food cards fit their slots', (t) async {
    // Stacks (the fixed heights) are always full width.
    for (final (card, overrides, widths, heights) in [
      (const CalorieTrendPreviewCard(), _trends, [312.0], [null, 138.0, 184.0]),
      (
        const BodyweightTrendPreviewCard(),
        _trends,
        [312.0],
        [null, 138.0, 184.0],
      ),
      (
        const RemainingCaloriesCard(),
        _remaining(_left),
        [halfCardWidth, 312.0],
        [null, 184.0],
      ),
      (const CalorieTrendPreviewCard(), _trends, [halfCardWidth], [null]),
      (const BodyweightTrendPreviewCard(), _trends, [halfCardWidth], [null]),
      (const QuickScanWidget(), <Override>[], [312.0], [null, 184.0]),
    ]) {
      for (final width in widths) {
        for (final height in heights) {
          // At text scale 2 only the slot that sizes itself has to fit; the
          // fixed stack slots overflow there in Standard too.
          for (final scale in [1.0, if (height == null) 2.0]) {
            await pumpCard(
              t,
              card,
              overrides: overrides,
              width: width,
              height: height,
              textScale: scale,
            );
            expect(
              t.takeException(),
              isNull,
              reason: '${card.runtimeType} $width x $height @$scale',
            );
          }
        }
      }
    }
  });
}
