import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/features/sleep/domain/wake_pattern.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_wake_pattern_card.dart';

void main() {
  Future<void> pump(WidgetTester tester, List<WeekdayWake> pattern) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            // A Wednesday, so tomorrow is Thursday.
            child: SleepWakePatternCard(
              pattern: pattern,
              today: DateTime(2026, 12, 9),
            ),
          ),
        ),
      ),
    );
  }

  List<WeekdayWake> week({bool known = true}) => [
    for (var d = 1; d <= 7; d++)
      known && d != DateTime.sunday
          ? WeekdayWake(
              weekday: d,
              nights: 10,
              early: 390 + d,
              typical: 400 + d,
              late: 420 + d,
            )
          : WeekdayWake(weekday: d, nights: 1),
  ];

  testWidgets('says when the user usually wakes tomorrow and each day', (
    tester,
  ) async {
    await pump(tester, week());

    expect(
      find.text('Tomorrow is Thursday: you usually wake around 06:44.'),
      findsOneWidget,
    );
    expect(find.text('Mon'), findsOneWidget);
    expect(find.text('06:41'), findsOneWidget);
    expect(find.text('—'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('explains itself before there is data', (tester) async {
    await pump(tester, week(known: false));

    expect(find.textContaining('Shows up once'), findsOneWidget);
    expect(find.text('Mon'), findsNothing);
  });
}
