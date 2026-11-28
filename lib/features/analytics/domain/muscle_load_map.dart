import 'package:herculex/features/analytics/domain/muscle_recovery_v3.dart';

/// Which number colours the body map.
enum MuscleMapMetric {
  /// Working sets in the trailing 7 days.
  load,

  /// How far each muscle is from recovered, right now.
  fatigue,
}

/// One muscle group on the body map.
class MuscleLoad {
  const MuscleLoad({
    required this.muscle,
    required this.value,
    required this.intensity,
  });

  /// One of [MuscleRecoveryV3.groups].
  final String muscle;

  /// Sets for [MuscleMapMetric.load], fatigue percent for
  /// [MuscleMapMetric.fatigue].
  final double value;

  /// 0 (untouched) … 1 (as hot as the scale goes).
  final double intensity;

  bool get isTrained => intensity > 0;
}

/// Turns the recovery engine's per-muscle numbers into body-map colours.
///
/// Reads [MuscleGroupRecovery] rather than a separate query so the map always
/// agrees with the recovery card next to it.
abstract final class MuscleLoadMap {
  /// Weekly working sets at which a muscle reads fully loaded — the top of
  /// the commonly cited 10–20 hard sets per muscle per week.
  static const fullLoadSets = 20.0;

  /// Anything trained at all stays visible on the map.
  static const minVisibleIntensity = 0.12;

  static Map<String, MuscleLoad> compute(
    List<MuscleGroupRecovery> recovery,
    MuscleMapMetric metric,
  ) {
    final byMuscle = {for (final r in recovery) r.muscle: r};
    return {
      for (final muscle in MuscleRecoveryV3.groups)
        muscle: _load(muscle, byMuscle[muscle], metric),
    };
  }

  static MuscleLoad _load(
    String muscle,
    MuscleGroupRecovery? r,
    MuscleMapMetric metric,
  ) {
    if (r == null) {
      return MuscleLoad(muscle: muscle, value: 0, intensity: 0);
    }
    switch (metric) {
      case MuscleMapMetric.load:
        final sets = r.weeklySets;
        return MuscleLoad(
          muscle: muscle,
          value: sets,
          intensity: sets <= 0
              ? 0
              : (sets / fullLoadSets).clamp(minVisibleIntensity, 1.0),
        );
      case MuscleMapMetric.fatigue:
        final fatigue = (100 - r.recoveryScore).clamp(0, 100).toDouble();
        return MuscleLoad(
          muscle: muscle,
          value: fatigue,
          intensity: fatigue <= 0
              ? 0
              : (fatigue / 100).clamp(minVisibleIntensity, 1.0),
        );
    }
  }

  /// Muscles that registered anything, most loaded first.
  static List<MuscleLoad> ranked(Map<String, MuscleLoad> map) =>
      map.values.where((m) => m.isTrained).toList()
        ..sort((a, b) => b.value.compareTo(a.value));

  /// A muscle's number in words: "12 sets", "3.5 sets", "64% fatigued".
  static String describe(MuscleLoad load, MuscleMapMetric metric) {
    switch (metric) {
      case MuscleMapMetric.load:
        if (load.value <= 0) return 'No sets';
        // Secondary muscles earn fractional sets; one decimal is plenty.
        final sets = ((load.value * 10).round() / 10).clamp(0.1, 1e6);
        final text = sets == sets.roundToDouble()
            ? sets.toStringAsFixed(0)
            : sets.toStringAsFixed(1);
        return text == '1' ? '1 set' : '$text sets';
      case MuscleMapMetric.fatigue:
        if (load.value <= 0) return 'Recovered';
        return '${load.value.round()}% fatigued';
    }
  }
}
