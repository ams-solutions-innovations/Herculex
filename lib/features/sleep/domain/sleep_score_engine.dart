// Engine for calculating the sleep score.
// Pure Dart: no Flutter or Drift dependencies.

import 'package:herculex/features/sleep/domain/intelligence/circular_time.dart';
import 'package:herculex/features/sleep/domain/intelligence/intelligence_params.dart';
import 'package:herculex/features/sleep/domain/intelligence/metric_deviation.dart';
import 'package:herculex/features/sleep/domain/intelligence/robust_stats.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';

/// Qualitative tier derived from the composite sleep score.
enum SleepRecoveryCategory { optimal, prime, fair, deficit, critical }

/// What one part of the score contributed: [points] out of [max].
class ScoreContribution {
  const ScoreContribution({
    required this.label,
    required this.points,
    required this.max,
  });

  final String label;
  final double points;
  final double max;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ScoreContribution &&
          label == other.label &&
          points == other.points &&
          max == other.max;

  @override
  int get hashCode => Object.hash(label, points, max);
}

/// What the score needs to know about the user to judge a night against their
/// own normal rather than against population numbers.
class SleepScoreContext {
  const SleepScoreContext({
    required this.needHours,
    this.deviations = const [],
    this.usualBedtimeMinute,
    this.deepBaseline,
    this.remBaseline,
  });

  /// The sleep the user aims for, in hours.
  final double needHours;

  /// The night's metrics against the user's own baselines.
  final List<MetricDeviation> deviations;

  /// Minutes since midnight of the usual bedtime.
  final int? usualBedtimeMinute;

  /// The user's own deep and REM minutes, when they have enough nights.
  final RobustBaseline? deepBaseline;
  final RobustBaseline? remBaseline;
}

/// Evaluated sleep score, a tier and short guidance.
class SleepRecoveryScore {
  final int score;
  final SleepRecoveryCategory category;
  final String title;
  final String description;

  /// What each part of the score gave, largest part first. Empty for the
  /// population formula, which has no parts to show.
  final List<ScoreContribution> contributions;

  const SleepRecoveryScore({
    required this.score,
    required this.category,
    required this.title,
    required this.description,
    this.contributions = const [],
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SleepRecoveryScore &&
          runtimeType == other.runtimeType &&
          score == other.score &&
          category == other.category &&
          title == other.title &&
          description == other.description &&
          _sameContributions(contributions, other.contributions);

  @override
  int get hashCode =>
      Object.hash(score, category, title, description, contributions.length);

  @override
  String toString() =>
      'SleepRecoveryScore(score: $score, category: ${category.name}, title: "$title")';
}

bool _sameContributions(List<ScoreContribution> a, List<ScoreContribution> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// The sleep score: a 0–100 estimate that shows what moved it.
///
/// With a [SleepScoreContext] the night is judged against the user's own
/// normal: duration against their need (45 points), time awake against their
/// usual (15), bedtime against their usual (15), sleeping heart rate and HRV
/// against their usual (15) and the stages against their own (10). A part
/// without data hands its points to duration, so a night at need with nothing
/// else known still scores well. Without a context the population formula
/// runs as it always did.
class SleepScoreEngine {
  const SleepScoreEngine._();

  static SleepRecoveryScore calculate(
    SleepRecord record, {
    SleepScoreContext? context,
  }) {
    if (record.totalHours <= 0.0) {
      return const SleepRecoveryScore(
        score: 0,
        category: SleepRecoveryCategory.critical,
        title: 'Rough night',
        description: 'No sleep was recorded for this night.',
      );
    }
    return context == null ? _population(record) : _personal(record, context);
  }

  // ── Personal ───────────────────────────────────────────────────────────

  static SleepRecoveryScore _personal(
    SleepRecord record,
    SleepScoreContext context,
  ) {
    final need = context.needHours > 0
        ? context.needHours
        : (record.targetHours > 0 ? record.targetHours : 8.0);
    final durationFraction = (record.totalHours / need).clamp(0.0, 1.0);

    // Each part is a share of its points in [0, 1], or null without data.
    final parts = <({String label, double max, double? share})>[
      (
        label: 'Time awake',
        max: SleepIntelligenceParams.scoreAwakePoints,
        share: _awakeShare(context),
      ),
      (
        label: 'Bedtime',
        max: SleepIntelligenceParams.scoreBedtimePoints,
        share: _bedtimeShare(record, context),
      ),
      (
        label: 'Heart rate and HRV',
        max: SleepIntelligenceParams.scoreVitalsPoints,
        share: _vitalsShare(context),
      ),
      (
        label: 'Stages (estimate)',
        max: SleepIntelligenceParams.scoreStagePoints,
        share: _stageShare(record, context),
      ),
    ];

    final handedToDuration = parts
        .where((part) => part.share == null)
        .fold(0.0, (sum, part) => sum + part.max);
    final durationMax =
        SleepIntelligenceParams.scoreDurationPoints + handedToDuration;

    final contributions = <ScoreContribution>[
      ScoreContribution(
        label: 'Duration',
        points: durationFraction * durationMax,
        max: durationMax,
      ),
      for (final part in parts)
        if (part.share != null)
          ScoreContribution(
            label: part.label,
            points: part.share! * part.max,
            max: part.max,
          ),
    ]..sort((a, b) => b.points.compareTo(a.points));

    final total = contributions.fold(0.0, (sum, c) => sum + c.points);
    return _scored(
      total.round().clamp(0, 100),
      contributions,
      shortNight:
          durationFraction < SleepIntelligenceParams.scoreShortNightFraction,
    );
  }

  /// 1 at z ≤ 0 in the good direction, 0 at [SleepIntelligenceParams.scoreZeroZ]
  /// in the bad one, linear between.
  static double _share(double badDirectionZ) =>
      1.0 -
      (badDirectionZ / SleepIntelligenceParams.scoreZeroZ).clamp(0.0, 1.0);

  static double? _zOf(SleepScoreContext context, SleepMetric metric) {
    for (final d in context.deviations) {
      if (d.metric == metric) return d.z;
    }
    return null;
  }

  static double? _awakeShare(SleepScoreContext context) {
    final z = _zOf(context, SleepMetric.awake);
    return z == null ? null : _share(z);
  }

  static double? _bedtimeShare(SleepRecord record, SleepScoreContext context) {
    final bed = record.bedtime;
    final usual = context.usualBedtimeMinute;
    if (record.isManual || bed == null || usual == null) return null;
    final off = circularDiffMinutes(minuteOfDay(bed), usual).abs();
    const full = SleepIntelligenceParams.scoreFullBedtimeMin;
    const zero = SleepIntelligenceParams.scoreZeroBedtimeMin;
    if (off <= full) return 1.0;
    if (off >= zero) return 0.0;
    return (zero - off) / (zero - full);
  }

  static double? _vitalsShare(SleepScoreContext context) {
    final hrZ = _zOf(context, SleepMetric.sleepingHr);
    final hrvZ = _zOf(context, SleepMetric.hrv);
    final shares = [
      // A higher sleeping heart rate and a lower HRV are the bad directions.
      if (hrZ != null) _share(hrZ),
      if (hrvZ != null) _share(-hrvZ),
    ];
    if (shares.isEmpty) return null;
    return shares.reduce((a, b) => a + b) / shares.length;
  }

  static double? _stageShare(SleepRecord record, SleepScoreContext context) {
    final stages = record.stages;
    if (stages == null || stages.totalSleepMinutes <= 0) return null;
    // Only a shortfall costs points: more deep or REM than usual is not a
    // problem.
    double? shortfall(RobustBaseline? baseline, double minutes) =>
        baseline == null
        ? null
        : _share(
            -baseline.z(
              minutes,
              madFloor: SleepIntelligenceParams.stageMadFloorMin,
            ),
          );
    final shares = [
      ?shortfall(context.deepBaseline, stages.deepMinutes),
      ?shortfall(context.remBaseline, stages.remMinutes),
    ];
    if (shares.isEmpty) return null;
    return shares.reduce((a, b) => a + b) / shares.length;
  }

  // ── Population ─────────────────────────────────────────────────────────

  static SleepRecoveryScore _population(SleepRecord record) {
    final target = record.targetHours > 0 ? record.targetHours : 8.0;
    final durationRatio = (record.totalHours / target).clamp(0.0, 1.5);

    // 1. Duration Points (up to 50 pts)
    final double durationPts;
    if (durationRatio >= 1.0) {
      durationPts = 50.0;
    } else {
      durationPts = (durationRatio * 50.0).clamp(0.0, 50.0);
    }

    // 2. Deep Sleep Points (optimal ~15-25% = up to 25 pts)
    final double deepPts;
    if (record.stages != null && record.stages!.totalSleepMinutes > 0) {
      final deepPct = record.stages!.deepPercentage;
      if (deepPct >= 15.0 && deepPct <= 25.0) {
        deepPts = 25.0;
      } else if (deepPct < 15.0) {
        deepPts = (deepPct / 15.0 * 25.0).clamp(0.0, 25.0);
      } else {
        // Above 25% is still restorative, apply very mild taper
        deepPts = (25.0 - (deepPct - 25.0) * 0.4).clamp(18.0, 25.0);
      }
    } else {
      // Without stage telemetry, prorate based on overall duration
      deepPts = (durationRatio.clamp(0.0, 1.0) * 22.0);
    }

    // 3. REM Sleep Points (optimal ~20-25% = up to 15 pts)
    final double remPts;
    if (record.stages != null && record.stages!.totalSleepMinutes > 0) {
      final remPct = record.stages!.remPercentage;
      if (remPct >= 20.0 && remPct <= 25.0) {
        remPts = 15.0;
      } else if (remPct < 20.0) {
        remPts = (remPct / 20.0 * 15.0).clamp(0.0, 15.0);
      } else {
        remPts = (15.0 - (remPct - 25.0) * 0.3).clamp(11.0, 15.0);
      }
    } else {
      remPts = (durationRatio.clamp(0.0, 1.0) * 13.0);
    }

    // 4. Sleep Debt Penalty (up to -15 pts)
    final debt = record.sleepDebtHours;
    final double debtPenalty;
    if (debt > 0) {
      debtPenalty = (debt / 2.5 * 15.0).clamp(0.0, 15.0);
    } else {
      debtPenalty = 0.0;
    }

    // 5. Sleep Efficiency / Awake Penalty (up to -15 pts)
    double efficiencyPenalty = 0.0;
    final efficiency = record.sleepEfficiency;
    if (efficiency < 0.85) {
      efficiencyPenalty += ((0.85 - efficiency) / 0.35 * 12.0).clamp(0.0, 12.0);
    }
    if (record.stages != null && record.stages!.awakeMinutes > 45.0) {
      efficiencyPenalty += ((record.stages!.awakeMinutes - 45.0) / 45.0 * 5.0)
          .clamp(0.0, 5.0);
    }
    efficiencyPenalty = efficiencyPenalty.clamp(0.0, 15.0);

    final rawScore =
        durationPts + deepPts + remPts - debtPenalty - efficiencyPenalty;
    return _scored(rawScore.round().clamp(0, 100), const []);
  }

  // ── Tiers ──────────────────────────────────────────────────────────────

  /// A night well short of the need is never called good, however steady the
  /// rest of it was ([shortNight]): the number stays as it is, the tier does
  /// not climb past "OK night".
  static SleepRecoveryScore _scored(
    int score,
    List<ScoreContribution> contributions, {
    bool shortNight = false,
  }) {
    final (category, title, description) = switch (shortNight && score >= 75
        ? 60
        : score) {
      >= 90 => (
        SleepRecoveryCategory.optimal,
        'Great night',
        'A full night and a steady rhythm. You are well set up for a hard '
            'session.',
      ),
      >= 75 => (
        SleepRecoveryCategory.prime,
        'Good night',
        'A solid night. Train as planned.',
      ),
      >= 60 => (
        SleepRecoveryCategory.fair,
        'OK night',
        shortNight
            ? 'Short of what you need, though the rest of the night looked '
                  'usual. Stop a rep or two before failure.'
            : 'A little short of what you need. Train as planned, but stop a '
                  'rep or two before failure.',
      ),
      >= 40 => (
        SleepRecoveryCategory.deficit,
        'Short on recovery',
        'Well short of what you need. Consider trimming today\'s volume by '
            '15–20%.',
      ),
      _ => (
        SleepRecoveryCategory.critical,
        'Rough night',
        'Very little sleep. An easy session or a rest day is the better '
            'call today.',
      ),
    };
    return SleepRecoveryScore(
      score: score,
      category: category,
      title: title,
      description: description,
      contributions: contributions,
    );
  }
}
