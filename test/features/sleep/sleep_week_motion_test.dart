// The week's cards grow into their values: the night bars one after another,
// the debt meter and the pattern bars from their left edge. Reduce Motion
// shows each end state on the first frame.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/components/hx_reveal.dart';
import 'package:herculex/features/sleep/domain/intelligence/day_exposure.dart';
import 'package:herculex/features/sleep/domain/intelligence/personal_patterns.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_debt.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_debt_card.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_night_bars_card.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_patterns_card.dart';

final _monday = DateTime(2026, 12, 7);

final _nights = <SleepNightBar>[
  for (var i = 0; i < 7; i++)
    (day: _monday.add(Duration(days: i)), score: 60 + i * 5, why: null),
];

const _pattern = PersonalPattern(
  exposure: DayExposure.alcohol,
  outcome: PatternOutcome.sleepingHr,
  nWith: 8,
  nWithout: 40,
  medianWith: 58,
  medianWithout: 52,
  delta: 6,
  effectMads: 2.1,
  consistency: 0.75,
  nOnEffectSide: 6,
  pValue: 0.01,
  strength: PatternStrength.consistent,
);

Widget _host(Widget child, {bool reduceMotion = false}) => MediaQuery(
  data: MediaQueryData(disableAnimations: reduceMotion),
  child: MaterialApp(
    home: Scaffold(body: SingleChildScrollView(child: child)),
  ),
);

/// How far each grower has got, in the order they are on the page.
List<double> _scales(WidgetTester tester, {required bool vertical}) => [
  for (final t in tester.widgetList<Transform>(
    find.descendant(of: find.byType(HxGrow), matching: find.byType(Transform)),
  ))
    vertical ? t.transform.entry(1, 1) : t.transform.entry(0, 0),
];

void main() {
  group('night by night', () {
    Widget card({bool reduceMotion = false}) => _host(
      SleepNightBarsCard(nights: _nights, onOpen: (_) {}),
      reduceMotion: reduceMotion,
    );

    testWidgets('the bars rise one after another, oldest first', (
      tester,
    ) async {
      await tester.pumpWidget(card());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      final partway = _scales(tester, vertical: true);
      expect(partway, hasLength(7));
      for (var i = 1; i < partway.length; i++) {
        expect(partway[i], lessThanOrEqualTo(partway[i - 1]));
      }
      expect(partway.first, greaterThan(partway.last));

      await tester.pumpAndSettle();
      expect(_scales(tester, vertical: true), everyElement(1));
    });

    testWidgets('they all finish inside 1.5 seconds', (tester) async {
      await tester.pumpWidget(card());
      await tester.pump();
      await tester.pump(HxReveal.longest);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('with Reduce Motion they are full at once', (tester) async {
      await tester.pumpWidget(card(reduceMotion: true));
      expect(_scales(tester, vertical: true), everyElement(1));
      expect(tester.hasRunningAnimations, isFalse);
    });
  });

  group('the debt meter', () {
    Widget card({bool reduceMotion = false}) => _host(
      SleepDebtCard(
        debt: const SleepDebtResult(
          debtHours: 2,
          debtHoursWeekAgo: 1,
          series: [],
          missingNights: 0,
        ),
        week: [
          for (var i = 0; i < 7; i++)
            (day: _monday.add(Duration(days: i)), hours: 6.0 + i * 0.3),
        ],
        goalHours: 8,
        onEditGoal: () {},
      ),
      reduceMotion: reduceMotion,
    );

    testWidgets('fills from the left, and the week\'s rings pop in', (
      tester,
    ) async {
      await tester.pumpWidget(card());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      expect(_scales(tester, vertical: false).single, inExclusiveRange(0, 1));

      await tester.pumpAndSettle();
      expect(_scales(tester, vertical: false).single, 1);
    });

    testWidgets('with Reduce Motion it is full at once', (tester) async {
      await tester.pumpWidget(card(reduceMotion: true));
      expect(_scales(tester, vertical: false).single, 1);
      expect(tester.hasRunningAnimations, isFalse);
    });
  });

  group('your nights compared', () {
    Widget card({bool reduceMotion = false}) => _host(
      const SleepPatternsCard(patterns: [_pattern]),
      reduceMotion: reduceMotion,
    );

    testWidgets('the two bars grow, the second just after the first', (
      tester,
    ) async {
      await tester.pumpWidget(card());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final partway = _scales(tester, vertical: false);
      expect(partway, hasLength(2));
      expect(partway[0], greaterThan(partway[1]));

      await tester.pumpAndSettle();
      expect(_scales(tester, vertical: false), [1, 1]);
    });

    testWidgets('with Reduce Motion both are full at once', (tester) async {
      await tester.pumpWidget(card(reduceMotion: true));
      expect(_scales(tester, vertical: false), [1, 1]);
    });
  });
}
