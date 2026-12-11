import 'package:flutter/foundation.dart';
import 'package:health/health.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/health/data/health_grant_store.dart';
import 'package:herculex/features/health/data/health_service.dart';
import 'package:herculex/features/health/data/health_sync_marks.dart';
import 'package:herculex/features/health/domain/night_biometrics.dart';
import 'package:herculex/features/sleep/data/night_biometrics_store.dart';
import 'package:herculex/features/sleep/domain/sleep_kinds.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_clock.dart';
import 'fake_health_adapter.dart';

/// One reading from a Galaxy Watch, through Health Connect.
HealthDataPoint vitalPoint(
  HealthDataType type,
  DateTime at,
  num value, {
  String? uuid,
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
  sourceName: 'Galaxy Watch',
);

/// Heart rate 50 every half hour, and one reading each of HRV (40), breathing
/// rate (14) and blood oxygen (96).
List<HealthDataPoint> nightVitalPoints(DateTime bed, DateTime wake) => [
  for (var t = bed; t.isBefore(wake); t = t.add(const Duration(minutes: 30)))
    vitalPoint(HealthDataType.HEART_RATE, t, 50),
  vitalPoint(
    HealthDataType.HEART_RATE_VARIABILITY_RMSSD,
    bed.add(const Duration(hours: 1)),
    40,
  ),
  vitalPoint(
    HealthDataType.RESPIRATORY_RATE,
    bed.add(const Duration(hours: 2)),
    14,
  ),
  vitalPoint(
    HealthDataType.BLOOD_OXYGEN,
    bed.add(const Duration(hours: 3)),
    96,
  ),
];

/// A night as the health sync stores it: total, bedtime and wake time.
Future<void> seedTimedNight(
  AppDatabase db,
  String dateIso,
  DateTime bed,
  DateTime wake,
) => db.batch(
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

/// Every night in `nightly_biometrics`, by day.
Future<Map<String, NightBiometrics>> storedNightVitals(
  AppDatabase db,
) async => {
  for (final n in await NightBiometricsStore(db).watchSince('2000-01-01').first)
    n.dateIso: n,
};

/// A service whose grants and marks live in [prefs], as in the app, on
/// screen whenever [health] is.
HealthService nightVitalsService(
  AppDatabase db,
  FakeClock clock,
  FakeHealthAdapter health,
  SharedPreferences prefs,
) => HealthService(
  db,
  clock,
  health: health,
  grants: HealthGrantStore(prefs),
  nightVitalsGrants: HealthGrantStore(
    prefs,
    key: HealthGrantStore.nightVitalsKey,
  ),
  marks: HealthSyncMarks(prefs),
  isAppInForeground: () => health.inForeground,
);

extension NightVitalsFakeHealth on FakeHealthAdapter {
  void addPoints(Iterable<HealthDataPoint> added) {
    for (final p in added) {
      (points[p.type] ??= []).add(p);
    }
  }

  /// Reads of the overnight vitals, not of the sleep stages.
  Iterable<({List<HealthDataType> types, DateTime from, DateTime to})>
  get vitalReads => pointReads.where(
    (r) => r.types.any(nightVitalTypes(TargetPlatform.android).contains),
  );
}
