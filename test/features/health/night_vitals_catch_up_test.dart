import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health/health.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/health/data/health_service.dart';
import 'package:herculex/features/health/domain/night_biometrics.dart';
import 'package:herculex/features/sleep/data/night_biometrics_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
import '../../support/fake_health_adapter.dart';
import '../../support/night_vitals_fixtures.dart';
import '../../support/test_database.dart';

const _resp = HealthDataType.RESPIRATORY_RATE;
const _backfilled = 'health_night_vitals_backfilled_v1';
const _failedPasses = 'health_night_vitals_failed_passes_v1';
const _historyIn = 'health_sleep_history_imported_v2';

/// Runs [body] with the daily vitals deadline passing at once. Every other
/// timer keeps its length.
Future<T> _withDeadlineDue<T>(Future<T> Function() body) => runZoned(
  body,
  zoneSpecification: ZoneSpecification(
    createTimer: (self, parent, zone, duration, f) => parent.createTimer(
      zone,
      duration == nightVitalsDailyDeadline ? Duration.zero : duration,
      f,
    ),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final clock = FakeClock(DateTime(2026, 12, 7, 12));
  late AppDatabase db;
  late SharedPreferences prefs;
  late FakeHealthAdapter health;
  late DebugPrintCallback printBefore;

  // Last night, and a night only the 120-night back-fill reaches.
  final bed = DateTime(2026, 12, 5, 23);
  final wake = DateTime(2026, 12, 6, 7);
  final oldBed = DateTime(2026, 8, 19, 23);
  final oldWake = DateTime(2026, 8, 20, 7);

  HealthService service() => nightVitalsService(db, clock, health, prefs);
  Future<void> sync(HealthService s) async {
    await s.runDailySync();
    await s.pastSleepImport;
    await s.nightVitalsCatchUp;
  }

  Future<NightBiometrics?> storedNight(String dateIso) async =>
      (await storedNightVitals(db))[dateIso];
  Future<void> seedNight(String dateIso, DateTime bed, DateTime wake) async {
    await seedTimedNight(db, dateIso, bed, wake);
    health.addPoints(nightVitalPoints(bed, wake));
  }

  setUp(() async {
    printBefore = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    SharedPreferences.setMockInitialValues({
      // The sleep history is in, as for anyone who synced before.
      _historyIn: true,
    });
    prefs = await SharedPreferences.getInstance();
    db = await openTestDatabase();
    clock.set(DateTime(2026, 12, 7, 12));
    health = FakeHealthAdapter()..definiteAnswers = true;
    await seedNight('2026-12-06', bed, wake);
  });
  tearDown(() async {
    debugPrint = printBefore;
    await db.close();
  });

  group('the daily 30-night pass', () {
    test(
      'a night 5 days back gets its vitals once the back-fill is done',
      () async {
        await prefs.setBool(_backfilled, true);
        // Brought in by the sleep back-fill: the app was not opened that day.
        await seedNight(
          '2026-12-02',
          DateTime(2026, 12, 1, 23),
          DateTime(2026, 12, 2, 7),
        );

        await sync(service());

        final night = await storedNight('2026-12-02');
        expect(night, isNotNull, reason: 'beyond the daily three nights');
        expect(night!.hrSamples, 16);
        expect(night.respSamples, 1);
      },
    );

    test('runs once a day and leaves settled nights alone', () async {
      await prefs.setBool(_backfilled, true);
      await seedNight(
        '2026-12-02',
        DateTime(2026, 12, 1, 23),
        DateTime(2026, 12, 2, 7),
      );
      final s = service();
      await sync(s);
      final firstRead = await NightBiometricsStore(db).readAtFor('2026-12-02');

      health.pointReads.clear();
      clock.set(DateTime(2026, 12, 7, 18));
      await sync(s);
      expect(
        health.vitalReads.every((r) => !r.from.isBefore(DateTime(2026, 12, 4))),
        isTrue,
        reason: 'once a day: ${health.vitalReads.toList()}',
      );

      // The next day, the sleep back-fill has found an older night.
      await seedNight(
        '2026-11-25',
        DateTime(2026, 11, 24, 23),
        DateTime(2026, 11, 25, 7),
      );
      clock.set(DateTime(2026, 12, 8, 12));
      await sync(s);
      expect(await storedNight('2026-11-25'), isNotNull);
      expect(
        await NightBiometricsStore(db).readAtFor('2026-12-02'),
        firstRead,
        reason: 'read long after waking: settled',
      );
    });
  });

  group('reads with the app off screen', () {
    test(
      'a back-fill read in the background is not done, and is no failure',
      () async {
        await seedNight('2026-08-20', oldBed, oldWake);
        health.inForeground = false;
        final s = service();
        for (var i = 0; i < nightVitalsMaxFailedPasses + 2; i++) {
          clock.set(DateTime(2026, 12, 7, 12, i));
          await sync(s);
        }
        expect(
          prefs.getBool(_backfilled),
          isNull,
          reason: 'Health Connect answered with no readings',
        );
        expect(prefs.getInt(_failedPasses), isNull, reason: 'nothing failed');
        expect(await storedNight('2026-08-20'), isNull);

        health.inForeground = true;
        await sync(s);
        expect((await storedNight('2026-08-20'))!.respSamples, 1);
        expect((await storedNight('2026-12-06'))!.respSamples, 1);
        expect(prefs.getBool(_backfilled), isTrue);
      },
    );

    test('a read the app left the screen during is read again', () async {
      await seedNight('2026-08-20', oldBed, oldWake);
      health.duringRead = (types, from) {
        if (types.contains(_resp) && from.isBefore(DateTime(2026, 9))) {
          health.inForeground = false;
        }
      };
      final s = service();
      await sync(s);
      expect(prefs.getBool(_backfilled), isNull);
      expect((await storedNight('2026-08-20'))?.respSamples ?? 0, 0);

      health
        ..duringRead = null
        ..inForeground = true;
      clock.set(DateTime(2026, 12, 7, 18));
      await sync(s);
      expect((await storedNight('2026-08-20'))!.respSamples, 1);
      expect(prefs.getBool(_backfilled), isTrue);
    });
  });

  test('the daily sync waits for the last nights only so long', () async {
    await prefs.setBool(_backfilled, true);
    // The store does not answer the breathing-rate read.
    health.holdReads = (types, _) => types.contains(_resp);
    final s = service();

    final read = await _withDeadlineDue(
      s.runDailySync,
    ).timeout(const Duration(seconds: 5));
    expect(read.dateIso, '2026-12-07');
    await _withDeadlineDue(
      s.runDailySync,
    ).timeout(const Duration(seconds: 5));
    expect(
      health.vitalReads.where((r) => r.types.contains(_resp)),
      hasLength(1),
      reason: 'a second sync waits on the same read, it does not start one',
    );

    // The read goes on behind the sync and is saved once the store answers.
    health.releaseReads.complete();
    await s.nightVitalsCatchUp;
    expect((await storedNight('2026-12-06'))!.respSamples, 1);
  });
}
