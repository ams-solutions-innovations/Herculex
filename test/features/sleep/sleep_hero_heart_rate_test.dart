import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/health/domain/night_biometrics.dart';
import 'package:herculex/features/sleep/data/night_biometrics_store.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';
import 'package:herculex/features/sleep/domain/sleep_score_engine.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_hero_gauge.dart';

void main() {
  final record = SleepRecord.fromHours(
    dateIso: '2026-10-13',
    totalHours: 8,
    restingHr: 61,
  );

  Future<void> pumpGauge(WidgetTester tester, {NightBiometrics? night}) =>
      tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SleepHeroGauge(
                record: record,
                score: SleepScoreEngine.calculate(record),
                night: night,
              ),
            ),
          ),
        ),
      );

  testWidgets("shows the night's lowest heart rate, and says so", (
    tester,
  ) async {
    await pumpGauge(
      tester,
      night: const NightBiometrics(
        dateIso: '2026-10-13',
        sleepingHrBpm: 55,
        lowestHrBpm: 48,
        hrSamples: 40,
      ),
    );

    expect(find.text('LOWEST HR'), findsOneWidget);
    expect(find.text('48 bpm'), findsOneWidget);
    expect(find.text('61 bpm'), findsNothing);
  });

  testWidgets('falls back to the daily resting figure, labelled as daily', (
    tester,
  ) async {
    await pumpGauge(tester);

    expect(find.text('RESTING HR (DAY)'), findsOneWidget);
    expect(find.text('Daily reading'), findsOneWidget);
    expect(find.text('61 bpm'), findsOneWidget);
  });

  testWidgets('the sleeping figure is named apart from the daytime one', (
    tester,
  ) async {
    await pumpGauge(
      tester,
      night: const NightBiometrics(dateIso: '2026-10-13', sleepingHrBpm: 52),
    );

    expect(find.text('HR ASLEEP'), findsOneWidget);
    expect(find.text('52 bpm'), findsOneWidget);
  });

  testWidgets('the longer label fits a narrow phone', (tester) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await pumpGauge(tester);

    expect(tester.takeException(), isNull);
    expect(find.text('RESTING HR (DAY)'), findsOneWidget);
  });

  test('the night is watched by its date', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final store = NightBiometricsStore(db);

    final seen = <double?>[];
    final sub = store
        .watchFor('2026-10-13')
        .listen((night) => seen.add(night?.lowestHrBpm));
    addTearDown(sub.cancel);
    await pumpEventQueue();
    await store.save(
      const NightBiometrics(dateIso: '2026-10-12', lowestHrBpm: 50),
      readAt: DateTime(2026, 10, 12, 9),
    );
    await store.save(
      const NightBiometrics(dateIso: '2026-10-13', lowestHrBpm: 48),
      readAt: DateTime(2026, 10, 13, 9),
    );
    await pumpEventQueue();

    expect(seen.first, isNull);
    expect(seen.last, 48);
    expect(seen, isNot(contains(50)));
  });
}
