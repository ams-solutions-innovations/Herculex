// Sage says how sure it is under "What this means"; Standard is unchanged.

import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/analytics/application/daily_brief_providers.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_inputs.dart';
import 'package:herculex/features/analytics/presentation/widgets/trend_detail.dart';

import '../../support/card_harness.dart';
import '../../support/fake_clock.dart';
import 'daily_brief/brief_fixtures.dart';

Future<void> _pump(
  WidgetTester t,
  HxDesign design, {
  DailyBriefInputs? inputs,
  String? key,
}) => pumpCard(
  t,
  TrendDetail(initialKey: key),
  design: design,
  overrides: [
    clockProvider.overrideWithValue(FakeClock(now)),
    dailyBriefInputsProvider.overrideWith((ref) async => inputs ?? fullDay()),
  ],
);

void main() {
  testWidgets('sage says how sure it is', (t) async {
    await _pump(t, HxDesign.sage);

    expect(find.text('WHAT THIS MEANS'), findsOneWidget);
    expect(find.textContaining('How sure: '), findsOneWidget);
  });

  testWidgets('standard says nothing about it', (t) async {
    await _pump(t, HxDesign.standard);

    expect(find.text('WHAT THIS MEANS'), findsOneWidget);
    expect(find.textContaining('How sure: '), findsNothing);
  });

  testWidgets('sage gives no level to a lift not trained in months', (t) async {
    final stale = DailyBriefInputs(
      now: now,
      lifts: [
        BriefLift(
          exerciseId: 1,
          name: 'Bench Press',
          points: [day(200, 90), day(150, 100)],
        ),
      ],
    );
    await _pump(t, HxDesign.sage, inputs: stale, key: 'lift-1');
    await t.tap(find.text('1 year'));
    await t.pump(const Duration(seconds: 1));

    expect(find.text('WHAT THIS MEANS'), findsOneWidget);
    expect(find.textContaining('How sure: '), findsNothing);
  });
}
