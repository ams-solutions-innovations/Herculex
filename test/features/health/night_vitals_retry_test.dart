import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health/health.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/health/data/health_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
import '../../support/fake_health_adapter.dart';
import '../../support/night_vitals_fixtures.dart';
import '../../support/test_database.dart';

const _resp = HealthDataType.RESPIRATORY_RATE;
const _backfilled = 'health_night_vitals_backfilled_v1';

/// A read that fails for a moment: asking again later would work.
HealthException _timeout(HealthDataType type) =>
    HealthException(type, 'the query timed out');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final clock = FakeClock(DateTime(2026, 12, 7, 12));
  late AppDatabase db;
  late SharedPreferences prefs;
  late FakeHealthAdapter health;

  // A night only the 120-night back-fill reaches, and last night.
  final oldBed = DateTime(2026, 8, 19, 23);
  final oldWake = DateTime(2026, 8, 20, 7);
  final bed = DateTime(2026, 12, 5, 23);
  final wake = DateTime(2026, 12, 6, 7);

  Future<void> sync(HealthService s) async {
    await s.runDailySync();
    await s.pastSleepImport;
  }

  bool readsAugust() =>
      health.vitalReads.any((r) => r.from.isBefore(DateTime(2026, 9)));

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      // The sleep history is in, as for anyone who synced before.
      'health_sleep_history_imported_v2': true,
    });
    prefs = await SharedPreferences.getInstance();
    db = await openTestDatabase();
    clock.set(DateTime(2026, 12, 7, 12));
    health = FakeHealthAdapter()..definiteAnswers = true;
    await seedTimedNight(db, '2026-08-20', oldBed, oldWake);
    await seedTimedNight(db, '2026-12-06', bed, wake);
    health
      ..addPoints(nightVitalPoints(oldBed, oldWake))
      ..addPoints(nightVitalPoints(bed, wake));
  });
  tearDown(() => db.close());

  test(
    'a back-fill with a failed read is read again, settled nights too',
    () async {
      health.readErrors = {_resp: _timeout(_resp)};
      final s = nightVitalsService(db, clock, health, prefs);
      await sync(s);
      expect((await storedNightVitals(db))['2026-08-20']!.respSamples, 0);
      expect(prefs.getBool(_backfilled), isNull, reason: 'a read failed');

      health.readErrors = {};
      clock.set(DateTime(2026, 12, 7, 18));
      await sync(s);
      expect(
        (await storedNightVitals(db))['2026-08-20']!.respSamples,
        1,
        reason: 'read again, though read long after waking',
      );
      expect(prefs.getBool(_backfilled), isTrue);
    },
  );

  test(
    'a night saved while a read failed is read again after it leaves the last three days',
    () async {
      await prefs.setBool(_backfilled, true);
      final b = DateTime(2026, 12, 3, 23);
      final w = DateTime(2026, 12, 4, 7);
      await seedTimedNight(db, '2026-12-04', b, w);
      health
        ..addPoints(nightVitalPoints(b, w))
        ..readErrors = {_resp: _timeout(_resp)};
      clock.set(DateTime(2026, 12, 6, 12));
      final s = nightVitalsService(db, clock, health, prefs);
      await sync(s);
      expect((await storedNightVitals(db))['2026-12-04']!.respSamples, 0);

      health.readErrors = {};
      clock.set(DateTime(2026, 12, 8, 12));
      await sync(s);
      expect((await storedNightVitals(db))['2026-12-04']!.respSamples, 1);

      health.pointReads.clear();
      await sync(s);
      expect(
        health.vitalReads.every((r) => !r.from.isBefore(DateTime(2026, 12, 5))),
        isTrue,
        reason: 'a clean read ends the re-reading: ${health.vitalReads}',
      );
    },
  );

  test(
    'a read that always fails stops re-running the back-fill after a few syncs',
    () async {
      health.readErrors = {_resp: _timeout(_resp)};
      final s = nightVitalsService(db, clock, health, prefs);
      var backfills = 0;
      for (var i = 0; i < nightVitalsMaxFailedPasses + 3; i++) {
        health.pointReads.clear();
        clock.set(DateTime(2026, 12, 7, 12, i));
        await sync(s);
        if (readsAugust()) backfills++;
      }
      expect(backfills, nightVitalsMaxFailedPasses);
      expect(prefs.getBool(_backfilled), isTrue);
      final night = (await storedNightVitals(db))['2026-08-20']!;
      expect(night.hrSamples, 16, reason: 'what could be read is kept');
      expect(night.respSamples, 0);
    },
  );

  test(
    'a type not on this phone or not granted is no reason to read again',
    () async {
      health.readErrors = {
        _resp: PlatformException(
          code: 'INVALID_TYPE',
          message: 'Invalid dataTypeKey: RESPIRATORY_RATE',
        ),
        HealthDataType.SKIN_TEMPERATURE: HealthException(
          HealthDataType.SKIN_TEMPERATURE,
          'Not available on this Android device',
        ),
        HealthDataType.BLOOD_OXYGEN: HealthException(
          HealthDataType.BLOOD_OXYGEN,
          'SecurityException: permission denied',
        ),
      };
      final s = nightVitalsService(db, clock, health, prefs);
      await sync(s);
      expect(prefs.getBool(_backfilled), isTrue);

      health.pointReads.clear();
      clock.set(DateTime(2026, 12, 7, 18));
      await sync(s);
      expect(readsAugust(), isFalse);
    },
  );
}
