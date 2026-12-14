// What a night's sleep means for today's lifting: a rule-based suggestion, not a
// measurement. Pure Dart: no Flutter or Drift dependencies.

import 'package:herculex/features/sleep/domain/sleep_score_engine.dart';

/// Readiness tier for weightlifting and high-intensity resistance training.
enum LiftingReadinessLevel { peak, normal, cautious, compromised }

/// A suggested training adjustment for a night of sleep. The percentages are
/// rough estimates from simple rules, shown as such.
class SleepWeightliftingImpact {
  final LiftingReadinessLevel readinessLevel;
  final double volumeFactor;
  final int readinessPercent;
  final int strengthCapacityPercent;
  final double maxRecommendedRpe;
  final String statusBadge;
  final String headline;
  final String alertnessExplanation;
  final String muscleRepairExplanation;
  final List<String> tacticalTips;

  const SleepWeightliftingImpact({
    required this.readinessLevel,
    required this.volumeFactor,
    required this.readinessPercent,
    required this.strengthCapacityPercent,
    required this.maxRecommendedRpe,
    required this.statusBadge,
    required this.headline,
    required this.alertnessExplanation,
    required this.muscleRepairExplanation,
    required this.tacticalTips,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SleepWeightliftingImpact &&
          runtimeType == other.runtimeType &&
          readinessLevel == other.readinessLevel &&
          volumeFactor == other.volumeFactor &&
          readinessPercent == other.readinessPercent &&
          strengthCapacityPercent == other.strengthCapacityPercent &&
          maxRecommendedRpe == other.maxRecommendedRpe &&
          statusBadge == other.statusBadge &&
          headline == other.headline &&
          alertnessExplanation == other.alertnessExplanation &&
          muscleRepairExplanation == other.muscleRepairExplanation;

  @override
  int get hashCode => Object.hash(
    readinessLevel,
    volumeFactor,
    readinessPercent,
    strengthCapacityPercent,
    maxRecommendedRpe,
    statusBadge,
    headline,
    alertnessExplanation,
    muscleRepairExplanation,
  );

  @override
  String toString() =>
      'SleepWeightliftingImpact(readiness: ${readinessLevel.name}, '
      '$readinessPercent%, badge: "$statusBadge")';
}

/// Hours of sleep from which a night is treated as a normal one however far it
/// sits from the user's goal (heuristic: the common adult range starts here).
const _enoughSleepHours = 7.0;

/// Said when the score calls the night good but it was still under what
/// training likes: one story, not "Good night" above and "short night" below.
const _goodButShortHeadline =
    'Good sleep, but short: one set less per exercise';

/// Evaluation engine translating a night of sleep into weightlifting
/// adjustments.
class SleepWeightliftingEngine {
  const SleepWeightliftingEngine._();

  /// Evaluates sleep metrics to produce actionable strength training
  /// adjustments. [sleepDebt] is how many hours the night fell short of the
  /// user's goal; [sleepScore] is the night's score, when it has one.
  static SleepWeightliftingImpact evaluate({
    required double sleepHours,
    double? deepSleepHours,
    double? remSleepHours,
    double? sleepDebt,
    double? restingHr,
    int? sleepScore,
  }) {
    final effectiveDebt = sleepDebt ?? 0.0;
    final scoredGood =
        sleepScore != null && sleepScore >= SleepScoreEngine.goodNightScore;

    // Peak: 8.0+ hours, minimal debt
    if (sleepHours >= 8.0 && effectiveDebt <= 1.0) {
      return _buildPeakImpact(restingHr: restingHr);
    }

    // Normal: 7.0 - 7.9 hours, or 8+ with moderate accumulated debt
    if (sleepHours >= 7.0 && effectiveDebt <= 2.0) {
      return _buildNormalImpact(restingHr: restingHr);
    }

    // Cautious: 5.5 - 6.9 hours, or significant debt
    if (sleepHours >= 5.5) {
      return _buildCautiousImpact(
        sleepHours: sleepHours,
        shortOfGoal: effectiveDebt,
        deepHours: deepSleepHours,
        restingHr: restingHr,
        scoredGood: scoredGood,
      );
    }

    // Compromised: < 5.5 hours
    return _buildCompromisedImpact(
      sleepHours: sleepHours,
      restingHr: restingHr,
      scoredGood: scoredGood,
    );
  }

  static SleepWeightliftingImpact _buildPeakImpact({double? restingHr}) {
    final tips = [
      'Make the most of a good night: do the main compound lifts and heavy '
          'working sets early in the session.',
      'Working sets up to RPE 9.0-9.5 (1 rep in reserve) are fine on the top '
          'compound lifts.',
      'Full programmed volume is recommended; add a high-yield accessory set '
          'if you feel good.',
      'Keep your usual 3-5 minute rests on compound lifts.',
    ];

    if (restingHr != null && restingHr > 75.0) {
      tips.add(
        'Resting heart rate is a little high; add 2 minutes of '
        'movement-specific warm-up.',
      );
    }

    return SleepWeightliftingImpact(
      readinessLevel: LiftingReadinessLevel.peak,
      volumeFactor: 1.05,
      readinessPercent: 100,
      strengthCapacityPercent: 100,
      maxRecommendedRpe: 9.5,
      statusBadge: 'FULL CAPACITY',
      headline: 'Well rested: full training capacity',
      alertnessExplanation:
          'A full night supports alertness, reaction time and coordination, '
          'which suits heavy and technical lifting today.',
      muscleRepairExplanation:
          'Enough sleep gives your body the time it uses to recover from '
          'recent training.',
      tacticalTips: tips,
    );
  }

  static SleepWeightliftingImpact _buildNormalImpact({double? restingHr}) {
    final tips = [
      'Run the programmed working sets and loads without changes.',
      'Spend 5-8 minutes on movement-specific warm-ups.',
      'Keep top working sets at RPE 8.5-9.0 (1-2 reps in reserve); avoid '
          'unplanned grinding sets to failure.',
      'Drink to thirst during the session.',
    ];

    return SleepWeightliftingImpact(
      readinessLevel: LiftingReadinessLevel.normal,
      volumeFactor: 1.00,
      readinessPercent: 90,
      strengthCapacityPercent: 98,
      maxRecommendedRpe: 9.0,
      statusBadge: 'NORMAL CAPACITY',
      headline: 'Solid night: train as planned',
      alertnessExplanation:
          'Sleep was close to what most people need, so focus and '
          'coordination should be close to your usual.',
      muscleRepairExplanation:
          'Recovery from recent training should be within your usual range.',
      tacticalTips: tips,
    );
  }

  static SleepWeightliftingImpact _buildCautiousImpact({
    required double sleepHours,
    required double shortOfGoal,
    required bool scoredGood,
    double? deepHours,
    double? restingHr,
  }) {
    // A night of 7 hours or more is not short; it only falls short of a high
    // goal, and the copy must say so.
    final onlyShortOfGoal = sleepHours >= _enoughSleepHours;
    final tips = [
      'Trim 1-2 accessory sets per exercise or drop back-off volume by '
          '15-20%.',
      'Cap intensity at RPE 8.0 (keep 2-3 reps in reserve).',
      'Add 60-90 seconds of rest between heavy compound sets.',
      'Consider cluster sets (short 15-20 second pauses inside a set) to '
          'keep bar speed up without piling on fatigue.',
    ];

    if (deepHours != null && deepHours < 0.75) {
      tips.add(
        'Your device logged under 45 minutes of deep sleep (an estimate); '
        'take extra care with technique on squats and deadlifts.',
      );
    }

    return SleepWeightliftingImpact(
      readinessLevel: LiftingReadinessLevel.cautious,
      volumeFactor: 0.85,
      readinessPercent: 75,
      strengthCapacityPercent: 95,
      maxRecommendedRpe: 8.0,
      statusBadge: 'LIGHTER TODAY',
      headline: scoredGood
          ? _goodButShortHeadline
          : onlyShortOfGoal
          ? 'Short of your goal: ease volume back a little'
          : 'A short night: ease volume back',
      alertnessExplanation: onlyShortOfGoal
          ? 'You slept ${sleepHours.toStringAsFixed(1)} h, about '
                '${shortOfGoal.toStringAsFixed(1)} h short of your goal. '
                'That is enough for most people, so this is a small '
                'adjustment.'
          : 'Less sleep than you need usually means lower alertness and '
                'slower reactions, so heavy lifts can feel harder than they '
                'are.',
      muscleRepairExplanation:
          'With less sleep, recovery from recent training is likely to be '
          'slower, and soreness may feel worse.',
      tacticalTips: tips,
    );
  }

  static SleepWeightliftingImpact _buildCompromisedImpact({
    required double sleepHours,
    required bool scoredGood,
    double? restingHr,
  }) {
    final tips = [
      'Skip maximal 1-3 rep attempts and ballistic lifts such as heavy cleans '
          'and max deadlifts.',
      'Swap heavy free-weight loading of the spine for chest-supported '
          'machines or the leg press.',
      'Cut total working sets by 25-30% and keep at least 3-4 reps in '
          'reserve (max RPE 7.0-7.5).',
      'Put mobility, an easy warm-up and a good meal ahead of chasing '
          'volume.',
    ];

    return SleepWeightliftingImpact(
      readinessLevel: LiftingReadinessLevel.compromised,
      volumeFactor: 0.75,
      readinessPercent: 60,
      strengthCapacityPercent: 92,
      maxRecommendedRpe: 7.5,
      statusBadge: scoredGood
          ? 'LIGHTER TODAY'
          : 'TAKE IT EASY - CUT VOLUME 25%',
      headline: scoredGood
          ? _goodButShortHeadline
          : 'Very short night: keep today easy',
      alertnessExplanation:
          'After this little sleep, attention and reaction time usually '
          'drop, and heavy or technical lifts take more out of you.',
      muscleRepairExplanation:
          'Recovery from recent training is likely to lag, so extra volume '
          'today adds more fatigue than progress.',
      tacticalTips: tips,
    );
  }
}
