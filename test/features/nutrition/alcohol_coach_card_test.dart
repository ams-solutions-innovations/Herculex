import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/features/nutrition/application/alcohol_day_provider.dart';
import 'package:herculex/features/nutrition/domain/alcohol_day_summary.dart';
import 'package:herculex/features/nutrition/presentation/widgets/alcohol_coach_card.dart';

void main() {
  final day = DateTime(2026, 12, 13);

  Future<void> pump(WidgetTester tester, AlcoholDaySummary summary) =>
      tester.pumpWidget(
        ProviderScope(
          overrides: [
            alcoholDayProvider(day).overrideWith((ref) async => summary),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(body: AlcoholCoachCard(date: day)),
          ),
        ),
      );

  testWidgets('a day with drinks shows the count, kcal and the coach line', (
    tester,
  ) async {
    await pump(
      tester,
      const AlcoholDaySummary(
        grams: 28,
        kcal: 300,
        names: ['Beer'],
        goalKcal: 2000,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('2 drinks · ~300 kcal'), findsOneWidget);
    expect(find.textContaining('15% of your 2000 kcal goal'), findsOneWidget);
    expect(find.textContaining('REM'), findsOneWidget);
  });

  testWidgets('a dry day shows nothing', (tester) async {
    await pump(tester, AlcoholDaySummary.none);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('alcohol-coach-card')), findsNothing);
  });
}
