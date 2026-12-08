import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health/health.dart';
import 'package:herculex/app/synced_preferences.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/auth/data/device_scoped_preferences.dart';
import 'package:herculex/features/auth/data/local_account_wiper.dart';
import 'package:herculex/features/health/data/health_grant_store.dart';
import 'package:herculex/features/health/data/health_service.dart';
import 'package:herculex/features/health/data/health_sync_marks.dart';
import 'package:herculex/features/health/domain/health_read_state.dart';
import 'package:herculex/features/health/domain/night_biometrics.dart';
import 'package:herculex/features/sleep/data/night_biometrics_store.dart';
import 'package:herculex/features/sleep/data/sleep_repository.dart';
import 'package:herculex/features/sleep/domain/sleep_kinds.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
import '../../support/fake_health_adapter.dart';
import '../../support/test_database.dart';

const _hr = HealthDataType.HEART_RATE;
const _rmssd = HealthDataType.HEART_RATE_VARIABILITY_RMSSD;
const _resp = HealthDataType.RESPIRATORY_RATE;
const _spo2 = HealthDataType.BLOOD_OXYGEN;
const _skin = HealthDataType.SKIN_TEMPERATURE;

HealthDataPoint _vital(
  HealthDataType type,
  DateTime at,
  num value, {
  String? uuid,
  String sourceName = 'Galaxy Watch',
}) => HealthDataPoint(
  uuid: uuid ?? '${type.name}-${at.toIso8601String()}-$value',
  value: NumericHealthValue(numericValue: value),
  type: type,
  unit: HealthDataUnit.NO_UNIT,
  dateFrom: at,
  dateTo: at,
  sourcePlatform: HealthPlatformType.googleHealthConnect,
  sourceDeviceId: 'device',
  sourceId: 'com.sec.android.app.shealth',
  sourceName: sourceName,
);

HealthDataPoint _skinDelta(DateTime at, double delta, {double? baseline}) =>
    HealthDataPoint(
      uuid: 'skin-${at.toIso8601String()}',
      value: SkinTemperatureHealthValue(
        temperatureDelta: delta,
        baseline: baseline,
      ),
      type: _skin,
      unit: HealthDataUnit.DEGREE_CELSIUS,
      dateFrom: at,
      dateTo: at,
      sourcePlatform: HealthPlatformType.googleHealthConnect,
      sourceDeviceId: 'device',
      sourceId: 'com.sec.android.app.shealth',
      sourceName: 'Galaxy Watch',
    );

/// Heart rate 50 every half hour, one HRV, breathing and blood oxygen reading.
List<HealthDataPoint> _nightPoints(DateTime bed, DateTime wake) => [
  for (var t = bed; t.isBefore(wake); t = t.add(const Duration(minutes: 30)))
    _vital(_hr, t, 50),
  _vital(_rmssd, bed.add(const Duration(hours: 1)), 40),
  _vital(_resp, bed.add(const Duration(hours: 2)), 14),
  _vital(_spo2, bed.add(const Duration(hours: 3)), 96),
];

/// The sync permission set, pinned: Health Connect answers "not granted" to a
/// set with a type someone who connected earlier never saw.
const _syncTypes = [
  HealthDataType.STEPS,
  HealthDataType.ACTIVE_ENERGY_BURNED,
  HealthDataType.RESTING_HEART_RATE,
  HealthDataType.HEART_RATE,
  HealthDataType.SLEEP_SESSION,
  HealthDataType.SLEEP_ASLEEP,
  HealthDataType.SLEEP_LIGHT,
  HealthDataType.SLEEP_DEEP,
  HealthDataType.SLEEP_REM,
  HealthDataType.WATER,
  HealthDataType.NUTRITION,
  HealthDataType.WEIGHT,
  HealthDataType.WORKOUT,
  HealthDataType.MENSTRUATION_FLOW,
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final clock = FakeClock(DateTime(2026, 12, 7, 12));
  late AppDatabase db;
  late SharedPreferences prefs;
  late FakeHealthAdapter health;

  // Slept 23:00–07:00, filed under the day of waking.
  final bed = DateTime(2026, 12, 5, 23);
  final wake = DateTime(2026, 12, 6, 7);

  HealthService service() => HealthService(
    db,
    clock,
    health: health,
    grants: HealthGrantStore(prefs),
    nightVitalsGrants: HealthGrantStore(
      prefs,
      key: HealthGrantStore.nightVitalsKey,
    ),
    marks: HealthSyncMarks(prefs),
  );

  Future<void> seedNight(String dateIso, DateTime bed, DateTime wake) =>
      db.batch(
        (b) => b.insertAll(db.healthSamples, [
          HealthSamplesCompanion.insert(
            dateIso: dateIso,
            kind: SleepKinds.hours,
            value: wake.difference(bed).inMinutes / 60,
          ),
          HealthSamplesCompanion.insert(
            dateIso: dateIso,
            kind: SleepKinds.bedtime,
            value: bed.millisecondsSinceEpoch.toDouble(),
          ),
          HealthSamplesCompanion.insert(
            dateIso: dateIso,
            kind: SleepKinds.wakeTime,
            value: wake.millisecondsSinceEpoch.toDouble(),
          ),
        ]),
      );

  void addPoints(Iterable<HealthDataPoint> points) {
    for (final p in points) {
      (health.points[p.type] ??= []).add(p);
    }
  }

  Future<Map<String, NightBiometrics>> stored() async => {
    for (final n in await NightBiometricsStore(
      db,
    ).watchSince('2000-01-01').first)
      n.dateIso: n,
  };

  /// Reads of the overnight vitals (not the sleep stages).
  Iterable<({List<HealthDataType> types, DateTime from, DateTime to})>
  vitalReads() => health.pointReads.where(
    (r) => r.types.any(nightVitalTypes(TargetPlatform.android).contains),
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    db = await openTestDatabase();
    clock.set(DateTime(2026, 12, 7, 12));
    // Health Connect: definite answers, every read granted.
    health = FakeHealthAdapter()..definiteAnswers = true;
  });
  tearDown(() => db.close());

  test(
    'iOS asks for SDNN and wrist temperature, Android for RMSSD and skin temperature',
    () async {
      expect(nightVitalTypes(TargetPlatform.iOS), const [
        _hr,
        HealthDataType.HEART_RATE_VARIABILITY_SDNN,
        _resp,
        _spo2,
        HealthDataType.SLEEP_WRIST_TEMPERATURE,
      ]);
      expect(nightVitalTypes(TargetPlatform.android), const [
        _hr,
        _rmssd,
        _resp,
        _spo2,
        _skin,
      ]);

      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      health.definiteAnswers = false; // HealthKit
      expect(await service().requestNightVitalsAccess(), isTrue);
      final asked = health.authorizationRequestCalls.single;
      expect(asked.types, nightVitalTypes(TargetPlatform.iOS));
      expect(asked.access, everyElement(HealthDataAccess.READ));
    },
  );

  test('vitals are read only for nights with bedtime and wake time', () async {
    await seedNight('2026-12-06', bed, wake);
    // Last night has a total but no times.
    await db
        .into(db.healthSamples)
        .insert(
          HealthSamplesCompanion.insert(
            dateIso: '2026-12-07',
            kind: SleepKinds.hours,
            value: 7.5,
          ),
        );
    addPoints(_nightPoints(bed, wake));
    addPoints(
      _nightPoints(DateTime(2026, 12, 6, 23), DateTime(2026, 12, 7, 7)),
    );

    expect(await service().importNightVitals(), 1);

    final night = (await stored()).values.single;
    expect(night.dateIso, '2026-12-06');
    expect(night.sleepingHrBpm, 50);
    expect(night.hrvMs, 40);
    expect(night.hrvMethod, HrvMethod.rmssd);
    expect(night.respRateRpm, 14);
    expect(night.spo2Pct, 96);
    expect(night.source, 'com.sec.android.app.shealth|Galaxy Watch');
    expect(
      vitalReads().every((r) => r.to.isBefore(DateTime(2026, 12, 6, 23))),
      isTrue,
      reason: 'the untimed night is not read: ${vitalReads().toList()}',
    );
  });

  test('a hand-entered night gets no vitals', () async {
    await SleepRepository(db, clock).saveManualSleep(
      dateIso: '2026-12-06',
      totalHours: 8,
      bedtime: bed,
      wakeTime: wake,
    );
    addPoints(_nightPoints(bed, wake));

    expect(await service().importNightVitals(), 0);
    expect(await stored(), isEmpty);
    expect(vitalReads(), isEmpty);
  });

  test(
    'requesting night vitals leaves the sync permission check unchanged',
    () async {
      health.grantedReads = {}; // nothing granted yet: the prompt shows
      final s = service();
      expect(await s.requestNightVitalsAccess(), isTrue);
      expect(
        health.authorizationRequestCalls.single.types,
        nightVitalTypes(TargetPlatform.android),
      );
      expect(
        health.authorizationRequestCalls.single.access,
        everyElement(HealthDataAccess.READ),
      );
      expect(
        prefs.getBool(HealthGrantStore.syncKey),
        isNull,
        reason: 'the sync grant is its own',
      );

      health.permissionChecks.clear();
      await s.checkHasPermissions();
      final check = health.permissionChecks.single;
      expect(check.types, _syncTypes);
      expect(check.access, [
        for (final type in _syncTypes)
          {
                HealthDataType.WATER,
                HealthDataType.NUTRITION,
                HealthDataType.WORKOUT,
              }.contains(type)
              ? HealthDataAccess.READ_WRITE
              : HealthDataAccess.READ,
      ]);
    },
  );

  test('a failing vitals read leaves the daily sync result intact', () async {
    await seedNight('2026-12-06', bed, wake);
    health.points[HealthDataType.RESTING_HEART_RATE] = [
      _vital(HealthDataType.RESTING_HEART_RATE, DateTime(2026, 12, 7, 8), 52),
    ];
    List<Object?> summary(DailyHealthRead r) => [
      for (final read in [
        r.steps,
        r.activeKcal,
        r.restingHr,
        r.sleepHours,
        r.waterMl,
        r.foodKcal,
        r.weightKg,
      ]) ...[read.status, read.value],
    ];
    health.grantedReads = {}; // no vitals access: the import never runs
    final first = service();
    final control = summary(await first.runDailySync());
    await first.pastSleepImport;

    health.grantedReads = null;
    health.readErrors = {
      _hr: HealthException(_hr, 'store unavailable'),
      _rmssd: UnsupportedError('Health Connect is not available'),
      _resp: HealthException(_resp, 'store unavailable'),
      _spo2: HealthException(_spo2, 'store unavailable'),
      _skin: HealthException(_skin, 'Not available on this Android device'),
    };
    final read = await service().runDailySync();

    expect(read.restingHr.status, HealthReadStatus.available);
    expect(read.restingHr.value, 52);
    expect(summary(read), control);
    expect(vitalReads(), isNotEmpty, reason: 'the import did run');
    expect(await stored(), isEmpty);
  });

  test('the first grant back-fills 120 nights once', () async {
    // The sleep history is already in, as it is for anyone who synced before.
    await prefs.setBool('health_sleep_history_imported_v2', true);
    final oldBed = DateTime(2026, 8, 19, 23); // 109 days back
    final oldWake = DateTime(2026, 8, 20, 7);
    final tooOldBed = DateTime(2026, 7, 31, 23); // 128 days back
    final tooOldWake = DateTime(2026, 8, 1, 7);
    await seedNight('2026-12-06', bed, wake);
    await seedNight('2026-08-20', oldBed, oldWake);
    await seedNight('2026-08-01', tooOldBed, tooOldWake);
    addPoints(_nightPoints(bed, wake));
    addPoints(_nightPoints(oldBed, oldWake));
    addPoints(_nightPoints(tooOldBed, tooOldWake));

    final s = service();
    await s.runDailySync();
    await s.pastSleepImport;
    expect(
      (await stored()).keys,
      unorderedEquals(['2026-08-20', '2026-12-06']),
    );
    expect(prefs.getBool('health_night_vitals_backfilled_v1'), isTrue);

    health.pointReads.clear();
    clock.set(DateTime(2026, 12, 7, 18));
    await s.runDailySync();
    expect(vitalReads(), isNotEmpty);
    expect(
      vitalReads().every((r) => !r.from.isBefore(DateTime(2026, 12, 4))),
      isTrue,
      reason: 'later syncs read the last nights only: ${vitalReads().toList()}',
    );
  });

  test('until the sleep history is in, the back-fill is tried again', () async {
    await seedNight('2026-12-06', bed, wake);
    addPoints(_nightPoints(bed, wake));
    // The history import cannot finish (after a wipe it has not yet).
    health.readErrors = {
      HealthDataType.SLEEP_ASLEEP: HealthException(
        HealthDataType.SLEEP_ASLEEP,
        'store unavailable',
      ),
    };

    final s = service();
    await s.runDailySync();
    await s.pastSleepImport;
    expect((await stored()).keys, ['2026-12-06']);
    expect(
      prefs.getBool('health_night_vitals_backfilled_v1'),
      isNull,
      reason: 'most nights had no bedtime yet when it ran',
    );

    // A later sync brought the history in.
    await prefs.setBool('health_sleep_history_imported_v2', true);
    await s.runDailySync();
    expect(prefs.getBool('health_night_vitals_backfilled_v1'), isTrue);
  });

  test(
    'an unavailable type is not asked for or read; the rest still work',
    () async {
      health
        ..unavailableTypes = {_skin}
        ..grantedReads = {};
      expect(await service().requestNightVitalsAccess(), isTrue);
      expect(health.authorizationRequestCalls.single.types, const [
        _hr,
        _rmssd,
        _resp,
        _spo2,
      ]);

      health
        ..grantedReads = null
        ..readErrors = {_resp: HealthException(_resp, 'store unavailable')};
      await seedNight('2026-12-06', bed, wake);
      addPoints(_nightPoints(bed, wake));
      expect(await service().importNightVitals(), 1);

      final night = (await stored())['2026-12-06']!;
      expect(night.sleepingHrBpm, 50);
      expect(night.hrvMs, 40);
      expect(night.spo2Pct, 96);
      expect(night.respSamples, 0);
      expect(
        vitalReads().any((r) => r.types.contains(_skin)),
        isFalse,
        reason: 'the plugin fails any read that includes it',
      );
      expect(
        vitalReads().every((r) => r.types.length == 1),
        isTrue,
        reason: 'one type per read, so one failure cannot take the others',
      );
    },
  );

  group('access', () {
    test('one granted vital counts; heart rate alone does not', () async {
      health.grantedReads = {_hr};
      expect(
        await service().hasNightVitalsAccess(),
        isFalse,
        reason: 'heart rate comes with the health sync',
      );
      health.grantedReads = {_hr, _spo2};
      expect(await service().hasNightVitalsAccess(), isTrue);
    });

    test('HealthKit will not say: the remembered grant decides', () async {
      health.definiteAnswers = false;
      expect(await service().hasNightVitalsAccess(), isFalse);
      expect(await service().requestNightVitalsAccess(), isTrue);
      expect(
        await service().hasNightVitalsAccess(),
        isTrue,
        reason: 'relaunch',
      );
    });

    test('a definite no from the OS wins over the remembered grant', () async {
      await prefs.setBool(HealthGrantStore.nightVitalsKey, true);
      health.grantedReads = {};
      expect(await service().hasNightVitalsAccess(), isFalse);
    });

    test('a refused request is not remembered', () async {
      health
        ..definiteAnswers = false
        ..authorize = false;
      expect(await service().requestNightVitalsAccess(), isFalse);
      expect(prefs.getBool(HealthGrantStore.nightVitalsKey), isNull);
    });
  });

  test('a reading the store returns twice is counted once', () async {
    await seedNight('2026-12-06', bed, wake);
    addPoints(_nightPoints(bed, wake));
    addPoints([
      for (final p in _nightPoints(bed, wake))
        _vital(
          p.type,
          p.dateFrom,
          (p.value as NumericHealthValue).numericValue,
          uuid: 'copy-${p.uuid}',
        ),
    ]);

    await service().importNightVitals();

    final night = (await stored())['2026-12-06']!;
    expect(night.hrSamples, 16, reason: 'every half hour from 23:00 to 07:00');
    expect(night.hrvSamples, 1);
    expect(night.respSamples, 1);
    expect(night.spo2Samples, 1);
  });

  test(
    'a night read 6 h after waking is not read again, unless it is one of the last three',
    () async {
      final earlyBed = DateTime(2026, 11, 30, 23);
      final earlyWake = DateTime(2026, 12, 1, 7);
      await seedNight('2026-12-01', earlyBed, earlyWake);
      await seedNight('2026-12-06', bed, wake);
      addPoints(_nightPoints(earlyBed, earlyWake));
      addPoints(_nightPoints(bed, wake));

      final s = service();
      expect(await s.importNightVitals(nights: 10), 2);

      health.pointReads.clear();
      addPoints([_vital(_rmssd, bed.add(const Duration(hours: 4)), 60)]);
      expect(await s.importNightVitals(nights: 10), 1);
      expect((await stored())['2026-12-06']!.hrvSamples, 2);
      expect(
        vitalReads().every((r) => !r.from.isBefore(DateTime(2026, 12, 5))),
        isTrue,
        reason: '1 December is done: ${vitalReads().toList()}',
      );
    },
  );

  test('a night first read soon after waking is read again later', () async {
    await seedNight(
      '2026-12-01',
      DateTime(2026, 11, 30, 23),
      DateTime(2026, 12, 1, 7),
    );
    addPoints(
      _nightPoints(DateTime(2026, 11, 30, 23), DateTime(2026, 12, 1, 7)),
    );
    clock.set(DateTime(2026, 12, 1, 8));
    expect(await service().importNightVitals(), 1);

    clock.set(DateTime(2026, 12, 7, 12));
    expect(await service().importNightVitals(nights: 10), 1);
  });

  test('Health Connect skin temperature: a change, or a temperature with a '
      'baseline', () async {
    await seedNight('2026-12-06', bed, wake);
    final night2Bed = DateTime(2026, 12, 6, 23);
    final night2Wake = DateTime(2026, 12, 7, 7);
    await seedNight('2026-12-07', night2Bed, night2Wake);
    health.points[_skin] = [
      _skinDelta(bed.add(const Duration(hours: 2)), -0.25),
      _skinDelta(bed.add(const Duration(hours: 3)), -0.35),
      _skinDelta(night2Bed.add(const Duration(hours: 2)), 0.25, baseline: 33.5),
    ];

    expect(await service().importNightVitals(), 2);

    final nights = await stored();
    expect(nights['2026-12-06']!.tempKind, TempKind.delta);
    expect(nights['2026-12-06']!.tempC, closeTo(-0.3, 1e-9));
    expect(nights['2026-12-07']!.tempKind, TempKind.absolute);
    expect(nights['2026-12-07']!.tempC, closeTo(33.75, 1e-9));
  });

  test('a signal that could not be read keeps what is stored for it', () async {
    await seedNight('2026-12-06', bed, wake);
    addPoints(_nightPoints(bed, wake));
    final s = service();
    await s.importNightVitals();

    health.readErrors = {_hr: HealthException(_hr, 'store unavailable')};
    addPoints([_vital(_rmssd, bed.add(const Duration(hours: 4)), 60)]);
    expect(await s.importNightVitals(), 0);

    final night = (await stored())['2026-12-06']!;
    expect(night.hrSamples, 16);
    expect(night.sleepingHrBpm, 50);
  });

  test(
    'the night vitals keys leave with the account, like the health grant',
    () async {
      const keys = [
        HealthGrantStore.syncKey,
        HealthGrantStore.nightVitalsKey,
        'health_night_vitals_backfilled_v1',
      ];
      for (final key in keys) {
        expect(DeviceScopedPreferenceKeys.isDeviceScoped(key), isFalse);
        expect(SyncedPreferenceKeys.isSynced(key), isFalse, reason: key);
        await prefs.setBool(key, true);
      }

      await LocalAccountWiper(
        database: db,
        preferences: prefs,
      ).wipe(keepDeviceScoped: true);

      for (final key in keys) {
        expect(prefs.getBool(key), isNull, reason: key);
      }
    },
  );
}
