import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health/health.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/health/data/health_service.dart';
import 'package:herculex/features/sleep/domain/sleep_kinds.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
import '../../support/fake_health_adapter.dart';
import '../../support/night_vitals_fixtures.dart';
import '../../support/test_database.dart';

const _resp = HealthDataType.RESPIRATORY_RATE;
const _asleep = HealthDataType.SLEEP_ASLEEP;
const _backfilled = 'health_night_vitals_backfilled_v1';
const _rereadFrom = 'health_night_vitals_reread_from_v1';
const _historyIn = 'health_sleep_history_imported_v2';

/// A read that fails for a moment: asking again later would work.
HealthException _timeout(HealthDataType type) =>
    HealthException(type, 'the query timed out');

/// Runs [body] with every timer of a second or more firing at once, so any
/// timeout it sets passes straight away.
Future<T> _withTimeoutsDue<T>(Future<T> Function() body) => runZoned(
  body,
  zoneSpecification: ZoneSpecification(
    createTimer: (self, parent, zone, duration, f) => parent.createTimer(
      zone,
      duration >= const Duration(seconds: 1) ? Duration.zero : duration,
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

  // A night only the 120-night back-fill reaches, and last night.
  final oldBed = DateTime(2026, 8, 19, 23);
  final oldWake = DateTime(2026, 8, 20, 7);
  final bed = DateTime(2026, 12, 5, 23);
  final wake = DateTime(2026, 12, 6, 7);

  Future<void> sync(HealthService s) async {
    await s.runDailySync();
    await s.pastSleepImport;
    await s.nightVitalsCatchUp;
  }

  bool isAugust(DateTime from) => from.isBefore(DateTime(2026, 9));
  Iterable<Object> augustReads() =>
      health.vitalReads.where((r) => isAugust(r.from));
  bool readsAugust() => augustReads().isNotEmpty;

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
    await seedTimedNight(db, '2026-08-20', oldBed, oldWake);
    await seedTimedNight(db, '2026-12-06', bed, wake);
    health
      ..addPoints(nightVitalPoints(oldBed, oldWake))
      ..addPoints(nightVitalPoints(bed, wake));
  });
  tearDown(() async {
    debugPrint = printBefore;
    await db.close();
  });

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

  group('behind the sync', () {
    test(
      'the daily sync waits for the last nights, not the back-fill',
      () async {
        health.holdReads = (_, from) => isAugust(from);
        final s = nightVitalsService(db, clock, health, prefs);

        final read = await s.runDailySync().timeout(const Duration(seconds: 5));
        expect(read.dateIso, '2026-12-07');
        expect(
          (await storedNightVitals(db)).keys,
          ['2026-12-06'],
          reason: 'last night is in when the sync returns',
        );

        health.releaseReads.complete();
        await s.nightVitalsCatchUp;
        expect(
          (await storedNightVitals(db)).keys,
          unorderedEquals(['2026-08-20', '2026-12-06']),
        );
        expect(prefs.getBool(_backfilled), isTrue);
      },
    );

    test('two syncs at once run one back-fill', () async {
      health.holdReads = (_, from) => isAugust(from);
      final s = nightVitalsService(db, clock, health, prefs);
      await s.runDailySync().timeout(const Duration(seconds: 5));
      await s.runDailySync().timeout(const Duration(seconds: 5));

      health.releaseReads.complete();
      await s.nightVitalsCatchUp;
      expect(
        augustReads(),
        hasLength(nightVitalTypes(TargetPlatform.android).length),
        reason: 'one read per type of one back-fill',
      );
    });

    test(
      'the back-fill waits for the sleep history instead of running on every sync',
      () async {
        await prefs.remove(_historyIn);
        // The history import cannot finish (after a wipe it has not yet).
        health.readErrors = {
          _asleep: HealthException(_asleep, 'store unavailable'),
        };
        final s = nightVitalsService(db, clock, health, prefs);
        for (var i = 0; i < 3; i++) {
          clock.set(DateTime(2026, 12, 7, 12 + i));
          await sync(s);
        }
        expect(readsAugust(), isFalse);
        expect((await storedNightVitals(db)).keys, ['2026-12-06']);
        expect(prefs.getBool(_backfilled), isNull);

        // A later sync brought the history in.
        await prefs.setBool(_historyIn, true);
        await sync(s);
        expect(readsAugust(), isTrue);
        expect(prefs.getBool(_backfilled), isTrue);
      },
    );

    test(
      'a read that never answers is given up on, and read again later',
      () async {
        await prefs.setBool(_backfilled, true);
        health.holdReads = (types, _) => types.contains(_resp);
        final s = nightVitalsService(db, clock, health, prefs);

        await _withTimeoutsDue(
          s.runDailySync,
        ).timeout(const Duration(seconds: 5));
        await s.nightVitalsCatchUp.timeout(const Duration(seconds: 5));
        final night = (await storedNightVitals(db))['2026-12-06']!;
        expect(night.hrSamples, 16, reason: 'the other types are read');
        expect(night.respSamples, 0);
        expect(prefs.getString(_rereadFrom), isNotNull);

        health.holdReads = null;
        await sync(s);
        expect((await storedNightVitals(db))['2026-12-06']!.respSamples, 1);
        expect(prefs.getString(_rereadFrom), isNull);
      },
    );
  });

  group('the vitals can never fail the daily sync', () {
    test('a corrupt stored mark', () async {
      await prefs.setInt(_rereadFrom, 5); // a day belongs here
      final s = nightVitalsService(db, clock, health, prefs);
      final read = await s.runDailySync();
      expect(read.dateIso, '2026-12-07');
      await s.nightVitalsCatchUp;
    });

    test('a corrupt stored bedtime skips only its night', () async {
      await prefs.setBool(_backfilled, true);
      await db
          .into(db.healthSamples)
          .insert(
            HealthSamplesCompanion.insert(
              dateIso: '2026-12-05',
              kind: SleepKinds.bedtime,
              value: 1e16, // past the last day a DateTime can hold
            ),
          );
      await db
          .into(db.healthSamples)
          .insert(
            HealthSamplesCompanion.insert(
              dateIso: '2026-12-05',
              kind: SleepKinds.wakeTime,
              value: DateTime(2026, 12, 5, 7).millisecondsSinceEpoch.toDouble(),
            ),
          );
      final s = nightVitalsService(db, clock, health, prefs);
      await sync(s);
      expect((await storedNightVitals(db)).keys, ['2026-12-06']);
    });
  });
}
