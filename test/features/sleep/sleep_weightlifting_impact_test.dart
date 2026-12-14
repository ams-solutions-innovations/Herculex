import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/sleep/domain/sleep_weightlifting_impact.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_weightlifting_impact_card.dart';

const _combined = 'Good sleep, but short: one set less per exercise';

void main() {
  group('a good score on a night under the goal', () {
    test('tells one story instead of "a short night"', () {
      final impact = SleepWeightliftingEngine.evaluate(
        sleepHours: 6.6,
        sleepDebt: 1.4,
        sleepScore: 81,
      );

      expect(impact.headline, _combined);
      expect(impact.statusBadge, 'LIGHTER TODAY');
      expect(impact.volumeFactor, 0.85);
    });

    test('never says "short night" from a score of 75', () {
      for (final hours in [5.0, 5.5, 6.0, 6.9, 7.5]) {
        final impact = SleepWeightliftingEngine.evaluate(
          sleepHours: hours,
          sleepDebt: 9 - hours,
          sleepScore: 75,
        );

        expect(
          impact.headline.toLowerCase(),
          isNot(contains('short night')),
          reason: '$hours h',
        );
      }
    });

    test('keeps the short-night wording under 75 and without a score', () {
      for (final score in [74, null]) {
        final impact = SleepWeightliftingEngine.evaluate(
          sleepHours: 6.0,
          sleepDebt: 2.0,
          sleepScore: score,
        );

        expect(impact.headline, 'A short night: ease volume back');
        expect(impact.statusBadge, 'LIGHTER TODAY');
      }
    });
  });

  testWidgets('the card shows no alertness percentage, only the sentence', (
    tester,
  ) async {
    final impact = SleepWeightliftingEngine.evaluate(sleepHours: 6.0);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: SleepWeightliftingImpactCard(impact: impact),
          ),
        ),
      ),
    );

    expect(find.text('ALERTNESS'), findsNothing);
    expect(find.text('75%'), findsNothing);
    expect(find.text(impact.alertnessExplanation), findsOneWidget);
  });
}
