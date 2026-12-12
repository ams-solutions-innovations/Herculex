import 'package:drift/drift.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/health/domain/night_biometrics.dart';

/// The vitals of each night, one row per day, kept on this device only.
class NightBiometricsStore {
  NightBiometricsStore(this._db);

  final AppDatabase _db;

  /// Writes [night], replacing everything stored for the same day. [readAt] is
  /// when the health store was read, and comes back to the second.
  Future<void> save(NightBiometrics night, {required DateTime readAt}) => _db
      .into(_db.nightlyBiometrics)
      .insert(_rowFrom(night, readAt), mode: InsertMode.insertOrReplace);

  /// When the night of [dateIso] was last read, or null if nothing is stored.
  Future<DateTime?> readAtFor(String dateIso) async {
    final row = await (_db.select(
      _db.nightlyBiometrics,
    )..where((t) => t.dateIso.equals(dateIso))).getSingleOrNull();
    return row?.readAt;
  }

  /// The night of [dateIso], again on every write; null while nothing is
  /// stored for it.
  Stream<NightBiometrics?> watchFor(String dateIso) =>
      (_db.select(_db.nightlyBiometrics)
            ..where((t) => t.dateIso.equals(dateIso)))
          .watchSingleOrNull()
          .map((row) => row == null ? null : _nightFrom(row));

  /// The nights on or after [fromIso], oldest first, again on every write.
  Stream<List<NightBiometrics>> watchSince(String fromIso) =>
      _since(fromIso).watch().map((rows) => rows.map(_nightFrom).toList());

  /// The nights on or after [fromIso], oldest first, as stored now.
  Future<List<NightBiometrics>> nightsSince(String fromIso) async =>
      (await _since(fromIso).get()).map(_nightFrom).toList();

  SimpleSelectStatement<$NightlyBiometricsTable, NightlyBiometricData> _since(
    String fromIso,
  ) => _db.select(_db.nightlyBiometrics)
    ..where((t) => t.dateIso.isBiggerOrEqualValue(fromIso))
    ..orderBy([(t) => OrderingTerm.asc(t.dateIso)]);

  Future<void> deleteFor(String dateIso) => (_db.delete(
    _db.nightlyBiometrics,
  )..where((t) => t.dateIso.equals(dateIso))).go();

  static NightlyBiometricsCompanion _rowFrom(
    NightBiometrics night,
    DateTime readAt,
  ) => NightlyBiometricsCompanion.insert(
    dateIso: night.dateIso,
    source: Value(night.source),
    hrvSource: Value(night.hrvSource),
    respSource: Value(night.respSource),
    spo2Source: Value(night.spo2Source),
    tempSource: Value(night.tempSource),
    sleepingHrBpm: Value(night.sleepingHrBpm),
    lowestHrBpm: Value(night.lowestHrBpm),
    hrSamples: Value(night.hrSamples),
    hrvMs: Value(night.hrvMs),
    hrvMethod: Value(night.hrvMethod?.name),
    hrvSamples: Value(night.hrvSamples),
    respRateRpm: Value(night.respRateRpm),
    respSamples: Value(night.respSamples),
    spo2Pct: Value(night.spo2Pct),
    spo2MinPct: Value(night.spo2MinPct),
    spo2Low90Count: Value(night.spo2Low90Count),
    spo2Samples: Value(night.spo2Samples),
    tempC: Value(night.tempC),
    tempKind: Value(night.tempKind?.name),
    tempSamples: Value(night.tempSamples),
    readAt: readAt,
  );

  static NightBiometrics _nightFrom(NightlyBiometricData row) =>
      NightBiometrics(
        dateIso: row.dateIso,
        source: row.source,
        hrvSource: row.hrvSource,
        respSource: row.respSource,
        spo2Source: row.spo2Source,
        tempSource: row.tempSource,
        sleepingHrBpm: row.sleepingHrBpm,
        lowestHrBpm: row.lowestHrBpm,
        hrSamples: row.hrSamples,
        hrvMs: row.hrvMs,
        hrvMethod: HrvMethod.values.asNameMap()[row.hrvMethod],
        hrvSamples: row.hrvSamples,
        respRateRpm: row.respRateRpm,
        respSamples: row.respSamples,
        spo2Pct: row.spo2Pct,
        spo2MinPct: row.spo2MinPct,
        spo2Low90Count: row.spo2Low90Count,
        spo2Samples: row.spo2Samples,
        tempC: row.tempC,
        tempKind: TempKind.values.asNameMap()[row.tempKind],
        tempSamples: row.tempSamples,
      );
}
