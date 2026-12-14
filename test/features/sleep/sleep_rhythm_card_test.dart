import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_debt.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_rhythm.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_rhythm_card.dart';

void main() {
  Future<void> pumpCard(WidgetTester tester, double? laterMin) =>
      tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SleepRhythmCard(
                rhythm: SleepRhythm(weekendLaterMin: laterMin),
                debt: const SleepDebtResult(
                  debtHours: 1,
                  debtHoursWeekAgo: 1,
                  series: [],
                  missingNights: 0,
                ),
                use24h: true,
              ),
            ),
          ),
        ),
      );

  final sentences = <double?, String>{
    72: 'Weekends: you sleep about 70 min later than on weekdays.',
    -40: 'Weekends: you sleep about 40 min earlier than on weekdays.',
    8: 'Weekends: you sleep at about the same time as on weekdays.',
    null: 'Weekends: needs more nights.',
  };

  for (final MapEntry(key: laterMin, value: sentence) in sentences.entries) {
    testWidgets('weekend shift of $laterMin min reads as a sentence', (
      tester,
    ) async {
      await pumpCard(tester, laterMin);

      expect(find.text(sentence), findsOneWidget);
      expect(find.text('shifted vs weekdays'), findsNothing);
    });
  }
}
