import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/data/local/local_data_wipe.dart';
import 'package:herculex/features/health/domain/night_biometrics.dart';
import 'package:herculex/features/sleep/data/night_biometrics_store.dart';
import 'package:herculex/features/sleep/data/sleep_repository.dart';

import '../../support/fake_clock.dart';
import '../../support/test_database.dart';

/// A night with a different value in every field, so a column that is missing
/// or crossed with another one cannot round-trip by accident.
NightBiometrics _fullNight(String dateIso) => NightBiometrics(
  dateIso: dateIso,
  source: 'watch',
  hrvSource: 'ring',
  respSource: 'mat',
  spo2Source: 'band',
  tempSource: 'patch',
  sleepingHrBpm: 52.5,
  lowestHrBpm: 47.25,
  hrSamples: 41,
  hrvMs: 63.5,
  hrvMethod: HrvMethod.sdnn,
  hrvSamples: 7,
  respRateRpm: 14.25,
  respSamples: 12,
  spo2Pct: 96.5,
  spo2MinPct: 88.0,
  spo2Low90Count: 2,
  spo2Samples: 19,
  tempC: 34.75,
  tempKind: TempKind.absolute,
  tempSamples: 5,
);

NightBiometrics _night(String dateIso, {double hr = 52}) => NightBiometrics(
  dateIso: dateIso,
  source: 'watch',
  sleepingHrBpm: hr,
  hrSamples: 40,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final t1 = DateTime(2026, 12, 1, 8);
  final t2 = DateTime(2026, 12, 1, 14, 30);

  late AppDatabase db;
  late NightBiometricsStore store;

  setUp(() async {
    db = await openTestDatabase();
    store = NightBiometricsStore(db);
  });

  tearDown(() => db.close());

  Future<List<String>> storedDates() async => [
    for (final night in await store.watchSince('0000-01-01').first)
      night.dateIso,
  ];

  test('save replaces the row for the same night', () async {
    await store.save(_night('2026-12-01', hr: 52), readAt: t1);
    await store.save(_night('2026-12-01', hr: 54), readAt: t2);

    final rows = await store.watchSince('2026-11-01').first;
    expect(rows.single.sleepingHrBpm, 54);
    expect(await store.readAtFor('2026-12-01'), t2);
  });

  test('every field survives being saved and read back', () async {
    const other = NightBiometrics(
      dateIso: '2026-12-02',
      hrvSource: 'ring',
      tempSource: 'patch',
      hrvMs: 41,
      hrvMethod: HrvMethod.rmssd,
      hrvSamples: 3,
      tempC: -0.4,
      tempKind: TempKind.delta,
      tempSamples: 2,
    );
    await store.save(_fullNight('2026-12-01'), readAt: t1);
    await store.save(other, readAt: t1);

    expect(await store.watchSince('2026-12-01').first, [
      _fullNight('2026-12-01'),
      other,
    ]);
  });

  test('a replaced night keeps nothing from the earlier read', () async {
    await store.save(_fullNight('2026-12-01'), readAt: t1);
    await store.save(_night('2026-12-01'), readAt: t2);

    expect(await store.watchSince('2026-12-01').first, [_night('2026-12-01')]);
  });

  test(
    'watchSince returns nights on or after the date in ascending order',
    () async {
      for (final date in [
        '2026-12-03',
        '2026-11-30',
        '2026-12-01',
        '2026-12-02',
      ]) {
        await store.save(_night(date), readAt: t1);
      }

      final rows = await store.watchSince('2026-12-01').first;
      expect(
        [for (final night in rows) night.dateIso],
        ['2026-12-01', '2026-12-02', '2026-12-03'],
      );
    },
  );

  test('readAtFor is null for a night that was never stored', () async {
    await store.save(_night('2026-12-01'), readAt: t1);

    expect(await store.readAtFor('2026-12-01'), t1);
    expect(await store.readAtFor('2026-12-02'), isNull);
  });

  test('deleteFor removes only that night', () async {
    await store.save(_night('2026-12-01'), readAt: t1);
    await store.save(_night('2026-12-02'), readAt: t1);

    await store.deleteFor('2026-12-01');

    expect(await storedDates(), ['2026-12-02']);
  });

  test("deleteSleepForDate removes that night's vitals", () async {
    final repository = SleepRepository(db, FakeClock(t2));
    for (final date in ['2026-12-01', '2026-12-02']) {
      await repository.saveManualSleep(dateIso: date, totalHours: 7.5);
      await store.save(_night(date), readAt: t1);
    }

    await repository.deleteSleepForDate('2026-12-01');

    expect(await storedDates(), ['2026-12-02']);
  });

  test('local wipe clears nightly_biometrics', () async {
    final docs = await Directory.systemTemp.createTemp('hx_vitals_wipe_');
    addTearDown(() => docs.delete(recursive: true));
    await store.save(_fullNight('2026-12-01'), readAt: t1);

    await wipeAllLocalUserData(db, documentsDirectory: docs);

    expect(await storedDates(), isEmpty);
  });
}
