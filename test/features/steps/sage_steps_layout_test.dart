import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/steps/domain/step_lifting_correlation.dart';
import 'package:herculex/features/steps/domain/step_record.dart';
import 'package:herculex/features/steps/presentation/widgets/step_hourly_bar_chart.dart';
import 'package:herculex/features/steps/presentation/widgets/step_lifting_correlation_chart.dart';

import '../../support/card_harness.dart';

const _correlation = StepLiftingCorrelation(
  stepsVsRpePoints: [CorrelationPoint(6, 7), CorrelationPoint(17, 9)],
  r2Rpe: 0.62,
  stepsVsTonnagePoints: [],
  r2Tonnage: 0,
  rpeInsight: 'Sessions felt harder after long walking days.',
  tonnageInsight: '',
);

/// A phone-width screen minus the 20 px gutters the steps view uses.
const _cardWidth = 350.0;

void main() {
  testWidgets('the RPE chart header fits its R² chip in the card', (t) async {
    await pumpCard(
      t,
      const StepLiftingCorrelationChart(correlation: _correlation),
      width: _cardWidth,
      height: 500,
    );
    await t.pumpAndSettle();

    expect(t.takeException(), isNull);
  });

  testWidgets('the RPE axis labels stay on one line', (t) async {
    await pumpCard(
      t,
      const StepLiftingCorrelationChart(correlation: _correlation),
      width: _cardWidth,
      height: 500,
    );
    await t.pumpAndSettle();
    t.takeException(); // the header has its own test

    expect(t.getSize(find.text('RPE 10')).height, lessThan(18));
  });

  testWidgets('the hourly chart subtitle is not cut off', (t) async {
    final record = StepRecord.fromStepCount(
      dateIso: '2026-12-16',
      stepCount: 8420,
      goal: 10000,
      hourlySteps: const {12: 4200},
    );
    await pumpCard(
      t,
      StepHourlyBarChart(record: record),
      width: _cardWidth,
      height: 500,
    );
    await t.pumpAndSettle();

    final subtitle = t.renderObject<RenderParagraph>(
      find.text('Activity pacing throughout the day'),
    );
    expect(subtitle.didExceedMaxLines, isFalse);
  });
}
