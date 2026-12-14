// Last night in three short lines: what happened, what it means today and what
// to do about it. Pure Dart.

import 'package:herculex/features/sleep/domain/sleep_duration_format.dart';
import 'package:herculex/features/sleep/domain/sleep_score_engine.dart';
import 'package:herculex/features/sleep/domain/sleep_weightlifting_impact.dart';

/// A night within this many minutes of the usual is called about usual
/// (heuristic: nobody feels a ten-minute difference).
const _aboutUsualMinutes = 10;

/// Below this many minutes under the goal the night counts as long enough
/// (heuristic).
const _shortByMinutes = 30;

/// Debt from which tonight is for paying some of it back (heuristic).
const _debtWorthRepaying = 1.0;

/// Below this score the night is called short rather than OK.
const _okNightScore = 60;

enum SleepVerdictTone { good, ok, low }

/// What the button under the verdict does.
enum SleepVerdictAction { trainingDetails }

class SleepVerdictInput {
  const SleepVerdictInput({
    required this.score,
    required this.sleptHours,
    required this.needHours,
    required this.debtHours,
    required this.readiness,
    this.usualHours,
    this.deepAboveUsual = false,
    this.trainingTitle,
    this.bedtimeText,
  });

  /// Null while the user's normal is still being read.
  final int? score;
  final double sleptHours;
  final double needHours;

  /// The user's median night, once there are enough of them.
  final double? usualHours;
  final double debtHours;

  /// The lifting engine's tier, so this and the training details never
  /// disagree.
  final LiftingReadinessLevel readiness;
  final bool deepAboveUsual;

  /// Today's planned session, null when there is none.
  final String? trainingTitle;

  /// The suggested bedtime tonight, already formatted.
  final String? bedtimeText;
}

class SleepVerdict {
  const SleepVerdict({
    required this.headline,
    required this.whyItMatters,
    required this.whatToDo,
    required this.tone,
    this.action,
  });

  final String headline;
  final String whyItMatters;
  final String whatToDo;
  final SleepVerdictTone tone;
  final SleepVerdictAction? action;
}

SleepVerdict composeSleepVerdict(SleepVerdictInput input) {
  final shortBy = ((input.needHours - input.sleptHours) * 60).round();
  final isShort = shortBy >= _shortByMinutes;
  final tone = _tone(input, isShort);
  return SleepVerdict(
    headline: _headline(input, shortBy, isShort),
    whyItMatters: _today(input),
    whatToDo: _tonight(input, tone),
    tone: tone,
    // Nothing planned and nothing to adjust leaves nothing for a button to do.
    action:
        input.trainingTitle != null ||
            input.readiness == LiftingReadinessLevel.cautious ||
            input.readiness == LiftingReadinessLevel.compromised
        ? SleepVerdictAction.trainingDetails
        : null,
  );
}

SleepVerdictTone _tone(SleepVerdictInput input, bool isShort) {
  final score = input.score;
  if (input.readiness == LiftingReadinessLevel.compromised ||
      (score != null && score < _okNightScore)) {
    return SleepVerdictTone.low;
  }
  final good = score == null || score >= SleepScoreEngine.goodNightScore;
  return good && !isShort && input.readiness != LiftingReadinessLevel.cautious
      ? SleepVerdictTone.good
      : SleepVerdictTone.ok;
}

String formatSleepMinutes(int minutes) =>
    minutes < 60 ? '$minutes min' : formatSleepDuration(minutes / 60);

String? _againstUsual(SleepVerdictInput input) {
  final usual = input.usualHours;
  if (usual == null) return null;
  final diff = ((input.sleptHours - usual) * 60).round();
  if (diff.abs() < _aboutUsualMinutes) return 'about as long as usual';
  return '${formatSleepMinutes(diff.abs())} ${diff > 0 ? 'more' : 'less'} than usual';
}

String _headline(SleepVerdictInput input, int shortBy, bool isShort) {
  final score = input.score;
  final usual = _againstUsual(input);
  final deep = input.deepAboveUsual ? ', with plenty of deep sleep' : '';
  final slept = '${formatSleepDuration(input.sleptHours)} asleep';
  if (score == null) {
    final under = isShort
        ? ', ${formatSleepMinutes(shortBy)} under your goal'
        : '';
    return 'You slept ${formatSleepDuration(input.sleptHours)}$under.';
  }
  if (score >= SleepScoreEngine.goodNightScore) {
    // One story: a good night that was short says both, never just "short".
    return isShort
        ? 'Good sleep, but short: ${formatSleepMinutes(shortBy)} under your goal.'
        : 'A solid night: ${usual ?? slept}$deep.';
  }
  if (score >= _okNightScore) return 'An OK night: ${usual ?? slept}.';
  return isShort
      ? 'A short night: ${formatSleepMinutes(shortBy)} under your goal.'
      : 'A rough night: ${usual ?? slept}.';
}

String _today(SleepVerdictInput input) {
  final title = input.trainingTitle;
  return switch (input.readiness) {
    LiftingReadinessLevel.peak =>
      title == null
          ? "You're well rested. Nothing is planned today."
          : "You're well rested. Go heavy on $title.",
    LiftingReadinessLevel.normal =>
      title == null
          ? "You're recovered. Nothing is planned today."
          : "You're recovered. $title is a go.",
    LiftingReadinessLevel.cautious =>
      title == null
          ? 'Ease back a little today.'
          : '$title: do one set less per exercise.',
    LiftingReadinessLevel.compromised =>
      title == null ? 'Keep today easy.' : 'Go easy on $title: cut the volume.',
  };
}

String _tonight(SleepVerdictInput input, SleepVerdictTone tone) {
  final bedtime = input.bedtimeText;
  if (tone == SleepVerdictTone.low) {
    return bedtime == null
        ? 'Go to bed early tonight.'
        : 'Get to bed early: aim for $bedtime tonight.';
  }
  final repay =
      tone == SleepVerdictTone.ok || input.debtHours >= _debtWorthRepaying;
  if (bedtime == null) {
    return repay
        ? 'Go to bed a little earlier tonight.'
        : 'Keep your bedtime where it is tonight.';
  }
  return repay
      ? 'Make some back: bed by $bedtime tonight.'
      : 'Keep it going: bed by $bedtime tonight.';
}
