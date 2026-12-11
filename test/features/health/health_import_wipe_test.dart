import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health/health.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/data/local/local_data_wipe.dart';
import 'package:herculex/features/auth/data/local_account_wiper.dart';
import 'package:herculex/features/health/data/health_service.dart';
import 'package:herculex/features/sleep/domain/sleep_kinds.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
import '../../support/fake_health_adapter.dart';
import '../../support/night_vitals_fixtures.dart';
import '../../support/test_database.dart';

const _asleep = HealthDataType.SLEEP_ASLEEP;
const _backfilled = 'health_night_vitals_backfilled_v1';
const _historyIn = 'health_sleep_history_imported_v2';

HealthDataPoint _asleepPoint(DateTime from, DateTime to) => HealthDataPoint(
  uuid: 'asleep-${from.toIso8601String()}',
  value: NumericHealthValue(numericValue: to.difference(from).inMinutes),
  type: _asleep,
  unit: HealthDataUnit.MINUTE,
  dateFrom: from,
  dateTo: to,
  sourcePlatform: HealthPlatformType.googleHealthConnect,
  sourceDeviceId: 'device',
  sourceId: 'com.sec.android.app.shealth',
  sourceName: 'Galaxy Watch',
);

/// An account switch or Clear All Data while the health import still reads
/// in the background: what it read belonged to the person who just left.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final clock = FakeClock(DateTime(2026, 12, 7, 12));
  late AppDatabase db;
  late SharedPreferences prefs;
  late FakeHealthAdapter health;
  late DebugPrintCallback printBefore;

  bool beforeSeptember(DateTime from) => from.isBefore(DateTime(2026, 9));

  setUp(() async {
    printBefore = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    db = await openTestDatabase();
    clock.set(DateTime(2026, 12, 7, 12));
    health = FakeHealthAdapter()..definiteAnswers = true;
  });
  tearDown(() async {
    debugPrint = printBefore;
    await db.close();
  });

  test(
    'a vitals catch-up still reading when the data is wiped writes nothing',
    () async {
      await prefs.setBool(_historyIn, true);
      final bed = DateTime(2026, 12, 5, 23);
      final wake = DateTime(2026, 12, 6, 7);
      final oldBed = DateTime(2026, 8, 19, 23);
      final oldWake = DateTime(2026, 8, 20, 7);
      await seedTimedNight(db, '2026-12-06', bed, wake);
      await seedTimedNight(db, '2026-08-20', oldBed, oldWake);
      health
        ..addPoints(nightVitalPoints(bed, wake))
        ..addPoints(nightVitalPoints(oldBed, oldWake))
        // The back-fill is still reading August when the wipe comes.
        ..holdReads = (_, from) => beforeSeptember(from);
      final s = nightVitalsService(db, clock, health, prefs);
      await s.runDailySync();
      expect(
        (await storedNightVitals(db)).keys,
        ['2026-12-06'],
        reason: 'the daily pass is in',
      );

      await wipeAllLocalUserData(db);
      health.releaseReads.complete();
      await s.nightVitalsCatchUp;

      expect(await storedNightVitals(db), isEmpty);
      expect(prefs.getBool(_backfilled), isNull);
    },
  );

  test(
    'a past-sleep import still reading when the data is wiped writes nothing',
    () async {
      health
        ..grantedReads = {} // no overnight vitals: only the sleep import runs
        ..points[_asleep] = [
          _asleepPoint(DateTime(2026, 11, 30, 23), DateTime(2026, 12, 1, 7)),
        ]
        // The history import is still reading 2014 when the wipe comes.
        ..holdReads = (types, from) =>
            types.contains(_asleep) && from.isBefore(DateTime(2026));
      final s = nightVitalsService(db, clock, health, prefs);
      await s.runDailySync();

      await LocalAccountWiper(
        database: db,
        preferences: prefs,
      ).wipe(keepDeviceScoped: true);
      health.releaseReads.complete();
      await s.pastSleepImport;

      final sleep = await (db.select(
        db.healthSamples,
      )..where((t) => t.kind.isIn(SleepKinds.all))).get();
      expect(sleep, isEmpty);
      expect(
        prefs.getBool(_historyIn),
        isNull,
        reason: 'the next account reads the history for itself',
      );
    },
  );
}
