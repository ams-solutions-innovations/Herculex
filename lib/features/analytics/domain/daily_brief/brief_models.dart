/// What the daily brief says.
library;

import 'package:herculex/features/programs/domain/day_swap_planner.dart';

enum CallDomain { sleep, food, workout }

/// What a call's button does. The page decides how.
sealed class BriefAction {
  const BriefAction(this.label);

  final String label;
}

/// A notification ahead of tonight's bedtime.
final class RemindBedtime extends BriefAction {
  const RemindBedtime(super.label, {required this.at, required this.bedBy});

  final DateTime at;
  final DateTime bedBy;
}

final class OpenSleep extends BriefAction {
  const OpenSleep(super.label);
}

/// The Food tab, with the protein still to eat when that is the point.
final class OpenFood extends BriefAction {
  const OpenFood(super.label, {this.proteinToGoG});

  final int? proteinToGoG;
}

/// Bring the next upper day to today, after the user has seen every move.
final class SwapToUpper extends BriefAction {
  const SwapToUpper(super.label, {required this.plan});

  final DaySwapPlan plan;
}

final class OpenPlanned extends BriefAction {
  const OpenPlanned(super.label, {required this.scheduleId});

  final int scheduleId;
}

/// Make today's planned session lighter, as the Sleep page's Apply does: the
/// page shows the real sets before and after, and the change is undoable.
/// [fallback] is what the button opens when the session cannot be changed (it
/// belongs to no program, or has started).
final class ApplyLighter extends BriefAction {
  const ApplyLighter(
    super.label, {
    required this.scheduleId,
    required this.volumeFactor,
    required this.reason,
    required this.fallback,
  });

  final int scheduleId;
  final double volumeFactor;

  /// Why, in the words the confirm sheet opens with.
  final String reason;
  final OpenPlanned fallback;
}

final class OpenSession extends BriefAction {
  const OpenSession(super.label, {required this.sessionId});

  final int sessionId;
}

final class OpenTrain extends BriefAction {
  const OpenTrain(super.label);
}

class DailyCall {
  const DailyCall({
    required this.domain,
    required this.title,
    required this.line,
    required this.action,
    this.done = false,
  });

  final CallDomain domain;
  final String title;
  final String line;
  final BriefAction action;

  /// Already taken care of today.
  final bool done;
}

/// One line of "if all three go well".
typedef Expectation = ({String when, String text});

class Expectations {
  const Expectations({required this.lines, required this.basis});

  final List<Expectation> lines;

  /// What the numbers are estimated from.
  final String basis;
}

enum WinKind {
  proteinStreak,
  loggingStreak,
  earlyNights,
  newBest,
  bestSleepWeek,
}

class Win {
  const Win({required this.kind, required this.title, required this.line});

  final WinKind kind;
  final String title;
  final String line;
}

enum TrendKind { weight, lift, sleep, protein, restingHr }

/// Good is toward the user's goal, bad away from it. Neutral has no goal to
/// be judged against.
enum TrendStatus { good, bad, flat, neutral }

/// Where the hero points: one thing a day.
enum SubjectKind { recovery, sleep, protein, win }

class BriefSubject {
  const BriefSubject({
    required this.kind,
    required this.summary,
    required this.headline,
  });

  final SubjectKind kind;

  /// What happened, in one line.
  final String summary;

  /// What to do about it.
  final String headline;
}

/// One muscle group's bar on a story card.
typedef StoryBar = ({String label, int percent});

/// A label and value pair on a story card.
typedef StoryRow = ({String label, String value});

class StoryCard {
  const StoryCard({
    required this.title,
    this.text = const [],
    this.rows = const [],
    this.bars = const [],
    this.note,
  });

  final String title;
  final List<String> text;
  final List<StoryRow> rows;
  final List<StoryBar> bars;
  final String? note;
}
