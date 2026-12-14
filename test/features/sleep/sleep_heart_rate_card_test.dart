import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/health/domain/night_biometrics.dart';
import 'package:herculex/features/sleep/data/night_biometrics_store.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/sleep_page_harness.dart';

void main() {
  final record = SleepRecord.fromHours(
    dateIso: sleepPageIso,
    totalHours: 8,
    restingHr: 61,
  );

  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  testWidgets("shows the night's lowest heart rate, and says so", (
    tester,
  ) async {
    await pumpSleepPage(
      tester,
      prefs: prefs,
      record: record,
      biometrics: const NightBiometrics(
        dateIso: sleepPageIso,
        sleepingHrBpm: 55,
        lowestHrBpm: 48,
        hrSamples: 40,
      ),
    );

    expect(find.text('LOWEST HEART RATE'), findsOneWidget);
    expect(find.text('48 bpm'), findsOneWidget);
    expect(find.text('61 bpm'), findsNothing);
  });

  testWidgets('falls back to the daily resting figure, labelled as daily', (
    tester,
  ) async {
    await pumpSleepPage(tester, prefs: prefs, record: record);

    expect(find.text('RESTING HEART RATE (DAY)'), findsOneWidget);
    expect(
      find.text('A daily reading, not measured overnight.'),
      findsOneWidget,
    );
    expect(find.text('61 bpm'), findsOneWidget);
  });

  testWidgets('the sleeping figure is named apart from the daytime one', (
    tester,
  ) async {
    await pumpSleepPage(
      tester,
      prefs: prefs,
      record: record,
      biometrics: const NightBiometrics(
        dateIso: sleepPageIso,
        sleepingHrBpm: 52,
      ),
    );

    expect(find.text('HEART RATE ASLEEP'), findsOneWidget);
    expect(find.text('52 bpm'), findsOneWidget);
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
