import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/features/sleep/domain/intelligence/circular_time.dart';
import 'package:herculex/features/sleep/domain/intelligence/day_exposure.dart';
import 'package:herculex/features/sleep/domain/intelligence/intelligence_params.dart';
import 'package:herculex/features/sleep/domain/intelligence/iso_day.dart';
import 'package:herculex/features/sleep/domain/intelligence/metric_deviation.dart';
import 'package:herculex/features/sleep/domain/intelligence/night_features.dart';
import 'package:herculex/features/sleep/domain/intelligence/pattern_stats.dart';
import 'package:herculex/features/sleep/domain/intelligence/robust_stats.dart';

/// What a day's exposure is compared on. [madFloor] keeps a very steady
/// history from turning a small shift into a huge effect (heuristic, D22).
enum PatternOutcome {
  totalSleep('total sleep', 'min', true, false, 15.0),
  awake('time awake', 'min', false, false, 5.0),
  deep('deep sleep', 'min', true, true, 5.0),
  rem('REM sleep', 'min', true, true, 5.0),
  sleepingHr('sleeping heart rate', 'bpm', false, false, 1.0),
  hrv('HRV', 'ms', true, false, 3.0),

  /// Bedtime in minutes from the usual bedtime; "later" and "earlier" in copy
  /// (D13).
  bedtime('bedtime', 'min', false, false, 10.0);

  const PatternOutcome(
    this.label,
    this.unit,
    this.higherIsBetter,
    this.isEstimate,
    this.madFloor,
  );

  final String label;
  final String unit;
  final bool higherIsBetter;

  /// Stage lengths from a wrist device are estimates; copy says so.
  final bool isEstimate;
  final double madFloor;
}

enum PatternStrength { emerging, consistent }

/// A difference between the user's nights after one kind of day and all their
/// other nights. A correlation, never a cause.
class PersonalPattern {
  const PersonalPattern({
    required this.exposure,
    required this.outcome,
    required this.nWith,
    required this.nWithout,
    required this.medianWith,
    required this.medianWithout,
    required this.delta,
    required this.effectMads,
    required this.consistency,
    required this.nOnEffectSide,
    required this.pValue,
    required this.strength,
    this.firstNightIso,
    this.lastNightIso,
    this.exposedWeeks,
  });

  final DayExposure exposure;
  final PatternOutcome outcome;
  final int nWith;
  final int nWithout;
  final double medianWith;
  final double medianWithout;

  /// `medianWith − medianWithout`, in the outcome's unit.
  final double delta;

  /// [delta] in median absolute deviations of all nights.
  final double effectMads;

  /// Share of the exposed nights on the effect's side of the other nights'
  /// median, and how many nights that is.
  final double consistency;
  final int nOnEffectSide;
  final double pValue;
  final PatternStrength strength;

  /// The first and last night compared for [outcome].
  final String? firstNightIso;
  final String? lastNightIso;

  /// How many different weeks of that span held a night after [exposure], so
  /// a burst beside one old night can be told from a habit.
  final int? exposedWeeks;

  bool get isWorse => outcome.higherIsBetter ? delta < 0 : delta > 0;
}

typedef _Obs = ({NightFeatures night, double value, String? source});

/// The user's own patterns (spec §4): last 120 nights, each exposure against
/// each outcome with at least 4 nights with and 8 without, an effect of at
/// least half a MAD, a permutation test, Benjamini–Hochberg across everything
/// tested, and at least 60 % of the exposed nights on the effect's side.
List<PersonalPattern> findPersonalPatterns({
  required List<NightFeatures> nights,
  required Map<String, Set<DayExposure>> exposuresByNight,
  required String asOfIso,
}) {
  final from = addIsoDays(
    asOfIso,
    -(SleepIntelligenceParams.patternLookbackNights - 1),
  );
  final window = [
    for (final n in nights)
      if (n.dateIso.compareTo(from) >= 0 &&
          n.dateIso.compareTo(asOfIso) <= 0 &&
          exposuresByNight.containsKey(n.dateIso))
        n,
  ];

  final candidates = <_Candidate>[];
  for (final outcome in PatternOutcome.values) {
    final obs = _observations(outcome, window);
    if (obs.length <
        SleepIntelligenceParams.patternMinWith +
            SleepIntelligenceParams.patternMinWithout) {
      continue;
    }
    final spread = mad([for (final o in obs) o.value]);
    final scale = spread > outcome.madFloor ? spread : outcome.madFloor;

    for (final exposure in DayExposure.values) {
      final withIt = [
        for (final o in obs)
          if (exposuresByNight[o.night.dateIso]!.contains(exposure)) o.value,
      ];
      final without = [
        for (final o in obs)
          if (!exposuresByNight[o.night.dateIso]!.contains(exposure)) o.value,
      ];
      if (withIt.length < SleepIntelligenceParams.patternMinWith ||
          without.length < SleepIntelligenceParams.patternMinWithout) {
        continue;
      }
      final medianWith = median(withIt);
      final medianWithout = median(without);
      final effect = (medianWith - medianWithout) / scale;
      if (effect.abs() < SleepIntelligenceParams.patternMinEffectMads) continue;
      final compared = [for (final o in obs) o.night.dateIso]..sort();
      final opening = DateTime.parse(compared.first);
      final weeks = {
        for (final o in obs)
          if (exposuresByNight[o.night.dateIso]!.contains(exposure))
            opening.calendarDaysUntil(DateTime.parse(o.night.dateIso)) ~/ 7,
      };
      candidates.add(
        _Candidate(
          exposure: exposure,
          outcome: outcome,
          firstNightIso: compared.first,
          lastNightIso: compared.last,
          exposedWeeks: weeks.length,
          withIt: withIt,
          without: without,
          medianWith: medianWith,
          medianWithout: medianWithout,
          effectMads: effect,
          pValue: permutationPValue(
            withIt,
            without,
            permutations: SleepIntelligenceParams.patternPermutations,
            seed: SleepIntelligenceParams.patternSeed,
          ),
        ),
      );
    }
  }

  final discovered = benjaminiHochberg([
    for (final c in candidates) c.pValue,
  ], q: SleepIntelligenceParams.patternFdrQ);

  final patterns = <PersonalPattern>[];
  for (var i = 0; i < candidates.length; i++) {
    if (!discovered[i]) continue;
    final c = candidates[i];
    final delta = c.medianWith - c.medianWithout;
    final onSide = c.withIt
        .where((v) => delta > 0 ? v > c.medianWithout : v < c.medianWithout)
        .length;
    final consistency = onSide / c.withIt.length;
    if (consistency < SleepIntelligenceParams.patternMinConsistency) continue;
    patterns.add(
      PersonalPattern(
        exposure: c.exposure,
        outcome: c.outcome,
        nWith: c.withIt.length,
        nWithout: c.without.length,
        medianWith: c.medianWith,
        medianWithout: c.medianWithout,
        delta: delta,
        effectMads: c.effectMads,
        consistency: consistency,
        nOnEffectSide: onSide,
        pValue: c.pValue,
        firstNightIso: c.firstNightIso,
        lastNightIso: c.lastNightIso,
        exposedWeeks: c.exposedWeeks,
        strength:
            c.withIt.length >= SleepIntelligenceParams.patternConsistentWith &&
                consistency >= SleepIntelligenceParams.patternConsistentShare
            ? PatternStrength.consistent
            : PatternStrength.emerging,
      ),
    );
  }
  patterns.sort((a, b) => b.effectMads.abs().compareTo(a.effectMads.abs()));
  return patterns;
}

class _Candidate {
  const _Candidate({
    required this.exposure,
    required this.outcome,
    required this.withIt,
    required this.without,
    required this.medianWith,
    required this.medianWithout,
    required this.effectMads,
    required this.pValue,
    required this.firstNightIso,
    required this.lastNightIso,
    required this.exposedWeeks,
  });

  final DayExposure exposure;
  final PatternOutcome outcome;
  final String firstNightIso;
  final String lastNightIso;
  final int exposedWeeks;
  final List<double> withIt;
  final List<double> without;
  final double medianWith;
  final double medianWithout;
  final double effectMads;
  final double pValue;
}

/// The value of [outcome] for each night of [window] that has one, by night
/// date. Bedtime is in minutes from the window's usual bedtime, so values from
/// one window share a frame.
Map<String, double> outcomeValuesByNight(
  PatternOutcome outcome,
  List<NightFeatures> window,
) => {for (final o in _observations(outcome, window)) o.night.dateIso: o.value};

/// The night's value for [outcome] in every night that has one. Vitals come
/// only from the dominant device of the window, so two devices never mix.
List<_Obs> _observations(PatternOutcome outcome, List<NightFeatures> window) {
  double? value(NightFeatures n) => switch (outcome) {
    PatternOutcome.totalSleep => n.totalSleepMin,
    PatternOutcome.awake => n.isManual ? null : n.awakeMin,
    PatternOutcome.deep => n.isManual ? null : n.deepMin,
    PatternOutcome.rem => n.isManual ? null : n.remMin,
    PatternOutcome.sleepingHr => n.valueOf(SleepMetric.sleepingHr),
    PatternOutcome.hrv =>
      n.isManual || (n.vitals?.hrvMs ?? 0) <= 0 ? null : n.vitals!.hrvMs,
    PatternOutcome.bedtime => null, // handled below
  };

  if (outcome == PatternOutcome.bedtime) {
    final timed = [
      for (final n in window)
        if (!n.isManual && n.bedtime != null) n,
    ];
    if (timed.isEmpty) return const [];
    final usual = circularMeanMinutes([
      for (final n in timed) minuteOfDay(n.bedtime!),
    ]).round();
    return [
      for (final n in timed)
        (
          night: n,
          value: circularDiffMinutes(minuteOfDay(n.bedtime!), usual).toDouble(),
          source: null,
        ),
    ];
  }

  final metric = switch (outcome) {
    PatternOutcome.sleepingHr => SleepMetric.sleepingHr,
    PatternOutcome.hrv => SleepMetric.hrv,
    _ => null,
  };
  final all = <_Obs>[
    for (final n in window)
      if (value(n) != null)
        (
          night: n,
          value: value(n)!,
          source: metric == null ? null : sourceKeyFor(n, metric),
        ),
  ];
  if (metric == null) return all;

  final counts = <String, int>{};
  for (final o in all) {
    counts[o.source!] = (counts[o.source!] ?? 0) + 1;
  }
  if (counts.isEmpty) return const [];
  final dominant = counts.keys.reduce((a, b) {
    final more = counts[b]!.compareTo(counts[a]!);
    return more > 0 || (more == 0 && b.compareTo(a) < 0) ? b : a;
  });
  return [
    for (final o in all)
      if (o.source == dominant) o,
  ];
}
