import 'dart:math' as math;

import 'package:herculex/features/health/domain/night_biometrics.dart';
import 'package:herculex/features/sleep/domain/intelligence/circular_time.dart';
import 'package:herculex/features/sleep/domain/intelligence/intelligence_params.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';

/// Everything the engine knows about one night: the sleep record joined with
/// that night's vitals.
class NightFeatures {
  const NightFeatures({
    required this.dateIso,
    required this.totalSleepMin,
    this.isManual = false,
    this.bedtime,
    this.wakeTime,
    this.awakeMin,
    this.deepMin,
    this.remMin,
    this.lightMin,
    this.vitals,
  });

  /// The day (`yyyy-MM-dd`, local) the night belongs to.
  final String dateIso;

  /// Entered by hand: only its duration is trusted (no times, no vitals).
  final bool isManual;
  final double totalSleepMin;
  final DateTime? bedtime;
  final DateTime? wakeTime;
  final double? awakeMin;
  final double? deepMin;
  final double? remMin;
  final double? lightMin;
  final NightBiometrics? vitals;

  /// Natural log of the night's HRV in ms, the scale HRV is compared on.
  double? get lnHrv {
    final ms = vitals?.hrvMs;
    return ms == null || ms <= 0 ? null : math.log(ms);
  }

  /// Wall-clock minute halfway through the main sleep.
  int? get midpointMinute {
    final b = bedtime;
    final w = wakeTime;
    return b == null || w == null ? null : midpointMinuteOfDay(b, w);
  }

  /// The value [m] is judged on. A manual night has only its duration.
  double? valueOf(SleepMetric m) {
    if (m == SleepMetric.totalSleep) return totalSleepMin;
    if (isManual) return null;
    return switch (m) {
      SleepMetric.totalSleep => totalSleepMin,
      SleepMetric.awake => awakeMin,
      SleepMetric.sleepingHr => vitals?.sleepingHrBpm,
      SleepMetric.lowestHr => vitals?.lowestHrBpm,
      SleepMetric.hrv => lnHrv,
      SleepMetric.respRate => vitals?.respRateRpm,
      SleepMetric.spo2 => vitals?.spo2Pct,
      SleepMetric.temperature => vitals?.tempC,
    };
  }
}

/// The records joined with their vitals, oldest first. A manual night gets no
/// vitals: nothing about a hand-entered night says which hours they belong to.
List<NightFeatures> joinNights(
  List<SleepRecord> records,
  Map<String, NightBiometrics> vitals,
) {
  final sorted = [...records]..sort((a, b) => a.dateIso.compareTo(b.dateIso));
  return [
    for (final r in sorted)
      NightFeatures(
        dateIso: r.dateIso,
        isManual: r.isManual,
        totalSleepMin: r.totalHours * 60,
        bedtime: r.bedtime,
        wakeTime: r.wakeTime,
        awakeMin: r.stages?.awakeMinutes,
        deepMin: r.stages?.deepMinutes,
        remMin: r.stages?.remMinutes,
        lightMin: r.stages?.lightMinutes,
        vitals: r.isManual ? null : vitals[r.dateIso],
      ),
  ];
}
