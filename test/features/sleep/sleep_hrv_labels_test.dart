import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/sleep/domain/intelligence/hrv_trend.dart';
import 'package:herculex/features/sleep/domain/intelligence/intelligence_params.dart';
import 'package:herculex/features/sleep/domain/intelligence/metric_deviation.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_hrv_trend_card.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_vitals_card.dart';

Widget _app(Widget child) => MaterialApp(
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

/// One night's HRV of 60 ms against a usual of 52–64 ms.
const _lastNight = MetricDeviation(
  metric: SleepMetric.hrv,
  status: DeviationStatus.normal,
  value: 4.0943445622221, // ln 60
  usualRange: (low: 3.9512437185814, high: 4.1588830833596), // 52, 64
);

void main() {
  testWidgets('the two HRV ranges say what each one is', (tester) async {
    await tester.pumpWidget(
      _app(
        Column(
          children: [
            SleepVitalsCard(
              deviations: const [_lastNight],
              hasAccess: true,
              onAddVitals: () {},
            ),
            const SleepHrvTrendCard(
              trend: HrvTrend(
                status: HrvTrendStatus.withinRange,
                series: [],
                rollingMs: 72,
                bandLowMs: 66,
                bandHighMs: 84,
              ),
            ),
          ],
        ),
      ),
    );

    expect(find.text('Last night · your usual 52–64 ms'), findsOneWidget);
    expect(
      find.text('Weekly average 72 ms · your usual 66–84 ms'),
      findsOneWidget,
    );
    expect(
      find.text('Your weekly average is within your usual range.'),
      findsOneWidget,
    );
  });

  testWidgets('an older night is not called last night', (tester) async {
    await tester.pumpWidget(
      _app(
        SleepVitalsCard(
          deviations: const [_lastNight],
          hasAccess: true,
          isLastNight: false,
          onAddVitals: () {},
        ),
      ),
    );

    expect(find.text('This night · your usual 52–64 ms'), findsOneWidget);
    expect(find.textContaining('Last night'), findsNothing);
  });

  test('no HRV status speaks of a band', () {
    for (final status in HrvTrendStatus.values) {
      final text = SleepHrvTrendCard.statusText(
        HrvTrend(status: status, series: const []),
      );
      expect(text.toLowerCase(), isNot(contains('band')), reason: status.name);
    }
  });
}
