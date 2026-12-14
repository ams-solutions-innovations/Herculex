/// One day's brief: a subject, up to three calls, what to expect, what has
/// gone well and where things are heading. Plain Dart over plain inputs, so
/// every sentence on the Insights page can be tested.
library;

import 'package:herculex/features/analytics/domain/daily_brief/brief_calls.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_inputs.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_models.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_outlook.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_regions.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_story.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_trends.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_wins.dart';
import 'package:herculex/features/sleep/domain/sleep_duration_format.dart';

/// Debt, or a short night, that makes sleep the day's subject.
const _bigDebtHours = 2.0;
const _veryShortHours = 1.5;

/// Yesterday under this share of the target makes protein the subject.
const _missedProtein = 0.8;

/// From this hour, a large gap today makes protein the subject.
const _lateHour = 17;
const _lateGapShare = 0.3;

class DailyBrief {
  const DailyBrief({
    this.subject,
    this.calls = const [],
    this.expectations,
    this.wins = const [],
    this.trends = const [],
    this.story = const [],
  });

  final BriefSubject? subject;
  final List<DailyCall> calls;
  final Expectations? expectations;
  final List<Win> wins;

  /// Over the last four weeks.
  final List<TrendRead> trends;
  final List<StoryCard> story;

  /// Nothing logged yet that anything could be said about.
  bool get isNew => calls.isEmpty && wins.isEmpty && trends.isEmpty;
}

DailyBrief composeDailyBrief(DailyBriefInputs inputs) {
  final calls = [?sleepCall(inputs), ?foodCall(inputs), ?workoutCall(inputs)];
  final wins = detectWins(inputs);
  final subject = _subject(inputs, calls, wins);
  return DailyBrief(
    subject: subject,
    calls: calls,
    expectations: calls.isEmpty ? null : buildExpectations(inputs),
    wins: wins,
    trends: [
      for (final source in trendSources(inputs))
        ?readTrend(source, TrendRange.weeks4, inputs.now),
    ],
    story: subject == null
        ? const []
        : buildStory(inputs, subject, calls, wins),
  );
}

/// The one thing to lead with: legs that are not ready for leg day, then lost
/// sleep, then protein, then good news.
BriefSubject? _subject(
  DailyBriefInputs inputs,
  List<DailyCall> calls,
  List<Win> wins,
) =>
    _recoverySubject(inputs, calls) ??
    _sleepSubject(inputs, calls) ??
    _proteinSubject(inputs, calls) ??
    (wins.isEmpty
        ? null
        : BriefSubject(
            kind: SubjectKind.win,
            summary: wins.first.title,
            headline: wins.first.line,
          ));

BriefSubject? _recoverySubject(DailyBriefInputs inputs, List<DailyCall> calls) {
  final recovery = inputs.recovery;
  final workout = calls
      .where((c) => c.domain == CallDomain.workout)
      .firstOrNull;
  if (recovery == null || workout == null || workout.done) return null;
  final legs = regionScore(recovery.scores, BodyRegion.legs);
  final upper = regionScore(recovery.scores, BodyRegion.upper);
  final upperNote = upper >= briefReadyScore ? ' · upper body ready' : '';
  if (workout.action is SwapToUpper) {
    return BriefSubject(
      kind: SubjectKind.recovery,
      summary: 'Legs $legs% recovered$upperNote',
      headline: 'Upper body today. Your legs need one more night.',
    );
  }
  if (workout.title == 'Go easier on legs') {
    return BriefSubject(
      kind: SubjectKind.recovery,
      summary: 'Legs $legs% recovered$upperNote',
      headline: 'Go easier on legs today.',
    );
  }
  if (workout.title == 'Go easier today') {
    return BriefSubject(
      kind: SubjectKind.recovery,
      summary: 'Upper body $upper% recovered',
      headline: 'Go easier on your upper body today.',
    );
  }
  return null;
}

BriefSubject? _sleepSubject(DailyBriefInputs inputs, List<DailyCall> calls) {
  final sleep = inputs.sleep;
  if (sleep == null || !calls.any((c) => c.domain == CallDomain.sleep)) {
    return null;
  }
  final last = sleep.lastNightHours;
  final String summary;
  if (sleep.debtHours >= _bigDebtHours) {
    summary = '${formatSleepDuration(sleep.debtHours)} behind on sleep';
  } else if (last != null && sleep.needHours - last >= _veryShortHours) {
    summary =
        'Last night: ${formatSleepDuration(last)} of '
        '${formatSleepDuration(sleep.needHours)}';
  } else {
    return null;
  }
  return BriefSubject(
    kind: SubjectKind.sleep,
    summary: summary,
    headline: 'An early night is the thing to do today.',
  );
}

BriefSubject? _proteinSubject(DailyBriefInputs inputs, List<DailyCall> calls) {
  final food = inputs.food;
  if (food == null || !calls.any((c) => c.domain == CallDomain.food)) {
    return null;
  }
  final target = food.proteinTargetG;
  BriefSubject subject(String summary) => BriefSubject(
    kind: SubjectKind.protein,
    summary: summary,
    headline: 'Protein is the gap today.',
  );
  final yesterday = proteinOn(food, inputs.now, ago: 1);
  if (yesterday != null && yesterday < target * _missedProtein) {
    return subject(
      'Yesterday: ${yesterday.round()} of ${target.round()} g protein',
    );
  }
  final today = proteinOn(food, inputs.now);
  if (today != null &&
      inputs.now.hour >= _lateHour &&
      target - today >= target * _lateGapShare) {
    return subject('${today.round()} of ${target.round()} g protein so far');
  }
  return null;
}
