import 'dart:math' as math;

import 'package:herculex/features/health/domain/night_biometrics.dart';
import 'package:herculex/features/sleep/domain/intelligence/night_features.dart';

String isoOf(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

DateTime dateOf(String iso) {
  final p = iso.split('-').map(int.parse).toList();
  return DateTime(p[0], p[1], p[2]);
}

/// `count` consecutive nights ending on [endIso] (inclusive), oldest first.
///
/// Deterministic: the noise comes from `Random(seed)` through Box–Muller.
/// Bedtime is 23:00 the evening before the night's date, wake time 07:00.
/// Every vitals signal names [source] as its device.
List<NightFeatures> syntheticNights({
  required int count,
  required String endIso,
  int seed = 7,
  double hrMean = 52,
  double hrSd = 2,
  double hrvMs = 60,
  double sleepMin = 450,
  String source = 'watch',
  HrvMethod method = HrvMethod.sdnn,
}) {
  final rng = math.Random(seed);
  double normal() {
    final u1 = 1 - rng.nextDouble();
    final u2 = rng.nextDouble();
    return math.sqrt(-2 * math.log(u1)) * math.cos(2 * math.pi * u2);
  }

  final end = dateOf(endIso);
  return [
    for (var i = count - 1; i >= 0; i--)
      () {
        final day = DateTime(end.year, end.month, end.day - i);
        final iso = isoOf(day);
        return NightFeatures(
          dateIso: iso,
          totalSleepMin: sleepMin + 20 * normal(),
          bedtime: DateTime(day.year, day.month, day.day - 1, 23),
          wakeTime: DateTime(day.year, day.month, day.day, 7),
          awakeMin: 30 + 8 * normal(),
          deepMin: 80 + 10 * normal(),
          remMin: 100 + 12 * normal(),
          lightMin: 270 + 20 * normal(),
          vitals: NightBiometrics(
            dateIso: iso,
            source: source,
            hrvSource: source,
            respSource: source,
            spo2Source: source,
            tempSource: source,
            sleepingHrBpm: hrMean + hrSd * normal(),
            lowestHrBpm: hrMean - 5 + hrSd * normal(),
            hrSamples: 200,
            hrvMs: hrvMs * math.exp(0.08 * normal()),
            hrvMethod: method,
            hrvSamples: 20,
            respRateRpm: 14 + 0.3 * normal(),
            respSamples: 30,
            spo2Pct: 96 + 0.5 * normal(),
            spo2Samples: 30,
            tempC: 0.15 * normal(),
            tempKind: TempKind.delta,
            tempSamples: 30,
          ),
        );
      }(),
  ];
}

/// [n] with its HRV (and where it came from) replaced.
NightFeatures withHrv(
  NightFeatures n, {
  double? ms,
  String? source,
  HrvMethod? method,
}) {
  final v = n.vitals!;
  return NightFeatures(
    dateIso: n.dateIso,
    isManual: n.isManual,
    totalSleepMin: n.totalSleepMin,
    bedtime: n.bedtime,
    wakeTime: n.wakeTime,
    awakeMin: n.awakeMin,
    deepMin: n.deepMin,
    remMin: n.remMin,
    lightMin: n.lightMin,
    vitals: NightBiometrics(
      dateIso: v.dateIso,
      source: v.source,
      hrvSource: source ?? v.hrvSource,
      respSource: v.respSource,
      spo2Source: v.spo2Source,
      tempSource: v.tempSource,
      sleepingHrBpm: v.sleepingHrBpm,
      lowestHrBpm: v.lowestHrBpm,
      hrSamples: v.hrSamples,
      hrvMs: ms ?? v.hrvMs,
      hrvMethod: method ?? v.hrvMethod,
      hrvSamples: v.hrvSamples,
      respRateRpm: v.respRateRpm,
      respSamples: v.respSamples,
      spo2Pct: v.spo2Pct,
      spo2Samples: v.spo2Samples,
      tempC: v.tempC,
      tempKind: v.tempKind,
      tempSamples: v.tempSamples,
    ),
  );
}

/// [n] with some numbers moved: handy for planting an effect in a few nights.
NightFeatures adjust(
  NightFeatures n, {
  double hrDelta = 0,
  double hrvFactor = 1,
  double deepDelta = 0,
  double sleepDelta = 0,
  int bedShiftMin = 0,
  String? hrSource,
}) {
  final v = n.vitals;
  return NightFeatures(
    dateIso: n.dateIso,
    isManual: n.isManual,
    totalSleepMin: n.totalSleepMin + sleepDelta,
    bedtime: n.bedtime?.add(Duration(minutes: bedShiftMin)),
    wakeTime: n.wakeTime,
    awakeMin: n.awakeMin,
    deepMin: n.deepMin == null ? null : n.deepMin! + deepDelta,
    remMin: n.remMin,
    lightMin: n.lightMin,
    vitals: v == null
        ? null
        : NightBiometrics(
            dateIso: v.dateIso,
            source: hrSource ?? v.source,
            hrvSource: v.hrvSource,
            respSource: v.respSource,
            spo2Source: v.spo2Source,
            tempSource: v.tempSource,
            sleepingHrBpm: v.sleepingHrBpm == null
                ? null
                : v.sleepingHrBpm! + hrDelta,
            lowestHrBpm: v.lowestHrBpm,
            hrSamples: v.hrSamples,
            hrvMs: v.hrvMs == null ? null : v.hrvMs! * hrvFactor,
            hrvMethod: v.hrvMethod,
            hrvSamples: v.hrvSamples,
            respRateRpm: v.respRateRpm,
            respSamples: v.respSamples,
            spo2Pct: v.spo2Pct,
            spo2Samples: v.spo2Samples,
            tempC: v.tempC,
            tempKind: v.tempKind,
            tempSamples: v.tempSamples,
          ),
  );
}
