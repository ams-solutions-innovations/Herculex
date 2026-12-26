import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/features/nutrition/application/nutrition_providers.dart';
import 'package:herculex/features/nutrition/presentation/views/nutrient_overview_view.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:herculex/design_system/components/hx_progress_ring.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/nutrition/domain/daily_totals.dart';
import 'package:herculex/features/nutrition/domain/macro_targets.dart';
import 'package:herculex/features/nutrition/presentation/views/nutrition_view.dart';
import 'package:herculex/features/nutrition/presentation/widgets/energy_hero_card.dart';
import 'package:herculex/features/nutrition/presentation/widgets/macro_rings.dart';

void main() {
  const targets = MacroTargets(
    kcal: 2093,
    proteinG: 165,
    carbsG: 214,
    fatG: 64,
  );

  Widget host(Widget child) => MaterialApp(
    theme: AppTheme.darkTheme,
    home: Scaffold(body: SingleChildScrollView(child: child)),
  );

  HxColors hxOf(WidgetTester tester) =>
      tester.element(find.byType(Scaffold)).hx;

  Color ringColor(WidgetTester tester, [Finder? within]) => tester
      .widget<HxProgressRing>(
        within == null
            ? find.byType(HxProgressRing).first
            : find
                  .descendant(of: within, matching: find.byType(HxProgressRing))
                  .first,
      )
      .color;

  group('EnergyHeroCard', () {
    testWidgets('under the goal: kcal left, and not red', (tester) async {
      await tester.pumpWidget(
        host(
          const EnergyHeroCard(
            totals: DailyTotals(
              kcal: 1561,
              proteinG: 71.3,
              carbsG: 186,
              fatG: 60.5,
            ),
            targets: targets,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('1561'), findsOneWidget);
      expect(find.text('532'), findsOneWidget);
      expect(find.text('kcal left'), findsOneWidget);
      expect(find.text('kcal over'), findsNothing);
      expect(ringColor(tester), isNot(hxOf(tester).danger));
      expect(find.textContaining('Goal 2093 kcal'), findsOneWidget);
    });

    testWidgets('over the goal: kcal over, in red', (tester) async {
      await tester.pumpWidget(
        host(
          const EnergyHeroCard(
            totals: DailyTotals(
              kcal: 2200,
              proteinG: 100,
              carbsG: 250,
              fatG: 80,
            ),
            targets: targets,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('107'), findsOneWidget);
      expect(find.text('kcal over'), findsOneWidget);
      expect(ringColor(tester), hxOf(tester).danger);
    });

    testWidgets('exactly on the goal is not over', (tester) async {
      await tester.pumpWidget(
        host(
          const EnergyHeroCard(
            totals: DailyTotals(
              kcal: 2093,
              proteinG: 100,
              carbsG: 250,
              fatG: 60,
            ),
            targets: targets,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('kcal over'), findsNothing);
      expect(ringColor(tester), isNot(hxOf(tester).danger));
    });

    testWidgets('no goal: says so and draws no verdict', (tester) async {
      await tester.pumpWidget(
        host(
          const EnergyHeroCard(
            totals: DailyTotals(kcal: 800, proteinG: 30, carbsG: 90, fatG: 30),
            targets: null,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('No calorie goal set yet.'), findsOneWidget);
      expect(find.text('kcal left'), findsNothing);
      expect(find.text('kcal over'), findsNothing);
    });

    testWidgets('every percentage says what it is a share of', (tester) async {
      await tester.pumpWidget(
        host(
          const EnergyHeroCard(
            totals: DailyTotals(
              kcal: 1561,
              proteinG: 71.3,
              carbsG: 186,
              fatG: 60.5,
            ),
            targets: targets,
          ),
        ),
      );
      await tester.pumpAndSettle();
      // The ring's percentage is "of it" (the goal); the split's heading says
      // it is a share of the day's energy.
      expect(find.textContaining('% of it'), findsOneWidget);
      expect(find.text("WHERE TODAY'S ENERGY CAME FROM"), findsOneWidget);
    });

    testWidgets('the energy split shares add up to 100 %', (tester) async {
      await tester.pumpWidget(
        host(
          const EnergySplit(
            totals: DailyTotals(
              kcal: 1561,
              proteinG: 71.3,
              carbsG: 186,
              fatG: 60.5,
            ),
          ),
        ),
      );
      final shares = [
        for (final w in tester.widgetList<Text>(find.textContaining('%')))
          int.parse(w.data!.replaceAll('%', '')),
      ];
      expect(shares, hasLength(3));
      expect(shares.reduce((a, b) => a + b), inInclusiveRange(99, 101));
    });

    testWidgets('the energy split bar is as tall as its track', (tester) async {
      await tester.pumpWidget(
        host(
          const EnergySplit(
            totals: DailyTotals(
              kcal: 1561,
              proteinG: 71.3,
              carbsG: 186,
              fatG: 60.5,
            ),
          ),
        ),
      );
      final segments = find.descendant(
        of: find.descendant(
          of: find.byType(EnergySplit),
          matching: find.byType(ClipRRect),
        ),
        matching: find.byType(ColoredBox),
      );
      expect(segments, findsNWidgets(3));
      for (final segment in segments.evaluate()) {
        expect(segment.size!.height, 14);
        expect(segment.size!.width, greaterThan(0));
      }
    });
  });

  group('MacroRings (the Food page)', () {
    testWidgets('the kcal ring is not red while you are under the goal', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(
          const MacroRings(
            totals: DailyTotals(
              kcal: 1561,
              proteinG: 71,
              carbsG: 186,
              fatG: 61,
            ),
            targets: targets,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final danger = hxOf(tester).danger;
      final colours = [
        for (final r in tester.widgetList<HxProgressRing>(
          find.byType(HxProgressRing),
        ))
          r.color,
      ];
      expect(colours, hasLength(4));
      expect(colours, isNot(contains(danger)));
    });

    testWidgets('a ring turns red only past its goal', (tester) async {
      await tester.pumpWidget(
        host(
          const MacroRings(
            totals: DailyTotals(
              kcal: 2100,
              proteinG: 71,
              carbsG: 186,
              fatG: 61,
            ),
            targets: targets,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final rings = tester
          .widgetList<HxProgressRing>(find.byType(HxProgressRing))
          .toList();
      final danger = hxOf(tester).danger;
      expect(rings.first.color, danger); // kcal: 2100 > 2093
      expect(rings.skip(1).map((r) => r.color), isNot(contains(danger)));
    });
  });

  group('meal macro chips', () {
    test('a 10 kcal snack no longer reads "C 180%"', () {
      // 4.5 g of carbs is 18 kcal of carbs: more than the entry's stored 10.
      final chips = mealMacroChipValues(
        proteinG: 0,
        carbsG: 4.5,
        fatG: 0,
        mode: MacroDisplayMode.percent,
      );
      expect(chips.carbs, '100%');
      expect(chips.protein, '0%');
      expect(chips.fat, '0%');
    });

    test('the three shares sum to 100 % for a normal meal', () {
      final chips = mealMacroChipValues(
        proteinG: 30,
        carbsG: 70,
        fatG: 20,
        mode: MacroDisplayMode.percent,
      );
      int v(String s) => int.parse(s.replaceAll('%', ''));
      expect(
        v(chips.protein) + v(chips.carbs) + v(chips.fat),
        inInclusiveRange(99, 101),
      );
    });

    test('grams mode shows grams; an empty meal shows a dash', () {
      final grams = mealMacroChipValues(
        proteinG: 30.4,
        carbsG: 70,
        fatG: 19.6,
        mode: MacroDisplayMode.grams,
      );
      expect((grams.protein, grams.carbs, grams.fat), ('30g', '70g', '20g'));
      final empty = mealMacroChipValues(
        proteinG: 0,
        carbsG: 0,
        fatG: 0,
        mode: MacroDisplayMode.percent,
      );
      expect(empty.protein, '—');
    });
  });

  group('NutrientOverviewView', () {
    Future<void> pumpOverview(WidgetTester tester, DailyTotals totals) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      tester.view
        ..physicalSize = const Size(700, 1600)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            dailyTotalsProvider.overrideWith(
              (ref, arg) => Stream.value(totals),
            ),
            effectiveTargetsProvider.overrideWith((ref, arg) async => targets),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: const NutrientOverviewView(),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('macro bars say "% of goal" and how much is left', (
      tester,
    ) async {
      await pumpOverview(
        tester,
        const DailyTotals(kcal: 1561, proteinG: 71.3, carbsG: 186, fatG: 60.5),
      );
      expect(find.text('43% of goal'), findsOneWidget); // protein
      expect(find.text('87% of goal'), findsOneWidget); // carbs
      expect(find.text('95% of goal'), findsOneWidget); // fat
      expect(find.text('93.7 g left'), findsOneWidget);
      expect(find.textContaining('over'), findsNothing);
    });

    testWidgets('a macro past its goal is flagged over, in red', (
      tester,
    ) async {
      await pumpOverview(
        tester,
        const DailyTotals(kcal: 2300, proteinG: 170, carbsG: 186, fatG: 60.5),
      );
      expect(find.text('5.0 g over'), findsOneWidget);
      expect(find.text('kcal over'), findsOneWidget);
    });
  });
}
