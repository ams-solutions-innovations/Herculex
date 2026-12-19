/// Today's call: one move each for sleep, food and training. A call is left
/// out when there is nothing to base it on.
library;

import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/core/utils/clock_text.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_inputs.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_models.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_regions.dart';
import 'package:herculex/features/analytics/domain/muscle_recovery_v3.dart';
import 'package:herculex/features/programs/domain/day_swap_planner.dart';
import 'package:herculex/features/programs/domain/session_focus.dart';
import 'package:herculex/features/sleep/domain/sleep_check_in.dart';
import 'package:herculex/features/sleep/domain/sleep_duration_format.dart';

const briefReadyScore = MuscleRecoveryV3.recoveredScoreThreshold;

/// Data older than this says nothing about today.
const briefFreshDays = 7;

/// How much of today's sets "Make it lighter" keeps. It is the factor the
/// recovery adjustment itself uses for poorly recovered muscles, so an accessory
/// gets floor(sets x 0.75) and a main lift is held to two sets.
const lighterSessionVolumeFactor = 0.75;

/// How long before the suggested bedtime the reminder goes off.
const _reminderLead = Duration(minutes: 30);

const _weekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

bool isWithin(DateTime date, DateTime now, int days) {
  final ago = date.calendarDaysUntil(now);
  return ago >= 0 && ago < days;
}

/// Protein logged on the day [ago] days back, or null when nothing was.
double? proteinOn(BriefFood? food, DateTime now, {int ago = 0}) {
  for (final d in food?.days ?? const <FoodDay>[]) {
    if (d.date.calendarDaysUntil(now) == ago) return d.proteinG;
  }
  return null;
}

bool trainsUpper(SessionFocus focus) =>
    focus == SessionFocus.upper ||
    focus == SessionFocus.push ||
    focus == SessionFocus.pull;

DailyCall? sleepCall(DailyBriefInputs inputs) {
  final sleep = inputs.sleep;
  if (sleep == null ||
      !sleep.nights.any((n) => isWithin(n.date, inputs.now, briefFreshDays))) {
    return null;
  }
  final last = sleep.lastNightHours;
  final String line;
  if (sleep.debtHours >= 1) {
    line =
        "You're ${formatSleepDuration(sleep.debtHours)} behind. "
        'An earlier night starts to make it up.';
  } else if (last != null && sleep.needHours - last >= 0.5) {
    line =
        'Last night was ${formatSleepDuration(last)}, under your '
        '${formatSleepDuration(sleep.needHours)}. Get to bed on time tonight.';
  } else if (sleep.mood == SleepMood.awful || sleep.mood == SleepMood.poor) {
    line = 'You woke up feeling rough. Keep tonight\'s bedtime steady.';
  } else {
    line = "You're on track. Keep the same bedtime tonight.";
  }

  String clock(DateTime t) => clockText(t, use24h: inputs.use24h);
  final bedBy = sleep.bedBy;
  final remindAt = bedBy?.subtract(_reminderLead);
  return DailyCall(
    domain: CallDomain.sleep,
    title: bedBy == null
        ? 'Aim for ${formatSleepDuration(sleep.needHours)} tonight'
        : 'Bed by ${clock(bedBy)}',
    line: line,
    done: sleep.reminderSet,
    action: remindAt != null && remindAt.isAfter(inputs.now)
        ? RemindBedtime(
            'Remind me at ${clock(remindAt)}',
            at: remindAt,
            bedBy: bedBy!,
          )
        : const OpenSleep('See sleep'),
  );
}

DailyCall? foodCall(DailyBriefInputs inputs) {
  final food = inputs.food;
  if (food == null ||
      food.proteinTargetG <= 0 ||
      !food.days.any((d) => isWithin(d.date, inputs.now, briefFreshDays))) {
    return null;
  }
  final target = food.proteinTargetG.round();
  final today = proteinOn(food, inputs.now);
  if (today == null) {
    return DailyCall(
      domain: CallDomain.food,
      title: 'Aim for $target g protein',
      line: 'Nothing logged yet today.',
      action: const OpenFood('Log food'),
    );
  }
  final eaten = today.round();
  final toGo = target - eaten;
  if (toGo <= 0) {
    return DailyCall(
      domain: CallDomain.food,
      title: 'Protein is done',
      line: '$eaten g today. Your target is $target g.',
      action: const OpenFood('See food'),
      done: true,
    );
  }
  final recovery = inputs.recovery;
  final legsWorking =
      recovery != null &&
      regionScore(recovery.scores, BodyRegion.legs) < briefReadyScore;
  return DailyCall(
    domain: CallDomain.food,
    title: 'Get to $target g protein',
    line:
        '$eaten g so far, $toGo g to go.'
        '${legsWorking ? ' Your legs use it to repair tonight.' : ''}',
    action: OpenFood('Add protein', proteinToGoG: toGo),
  );
}

DailyCall? workoutCall(DailyBriefInputs inputs) {
  final training = inputs.training;
  final session = training.today;
  if (session == null) {
    if (!training.hasPlan) return null;
    return const DailyCall(
      domain: CallDomain.workout,
      title: 'Rest day',
      line: 'Nothing planned today. Rest is when muscle is rebuilt.',
      action: OpenTrain('Open Train'),
    );
  }
  final open = OpenPlanned('Open workout', scheduleId: session.scheduleId);
  DailyCall call(
    String title,
    String line, {
    BriefAction? action,
    bool done = false,
  }) => DailyCall(
    domain: CallDomain.workout,
    title: title,
    line: line,
    action: action ?? open,
    done: done,
  );

  ApplyLighter lighter(String because) => ApplyLighter(
    'Make it lighter',
    scheduleId: session.scheduleId,
    volumeFactor: lighterSessionVolumeFactor,
    reason: '$because, so today gets fewer sets.',
    fallback: open,
  );

  if (session.isDone) {
    final id = session.completedSessionId;
    return call(
      'Workout done',
      '${session.title} is in your log for today.',
      action: id == null ? null : OpenSession('See workout', sessionId: id),
      done: true,
    );
  }
  if (session.isInProgress) {
    return call('Finish ${session.title}', "It's already under way.");
  }

  final recovery = inputs.recovery;
  final legs = recovery == null
      ? null
      : regionScore(recovery.scores, BodyRegion.legs);
  final upper = recovery == null
      ? null
      : regionScore(recovery.scores, BodyRegion.upper);

  if (training.swappedToday) {
    return call('${session.title} today', 'Brought forward.', done: true);
  }
  if (session.focus == SessionFocus.lower &&
      legs != null &&
      legs < briefReadyScore) {
    final swap = training.swap;
    if (swap != null && upper != null && upper >= briefReadyScore) {
      return call(
        'Upper body, not legs',
        'Legs are $legs% recovered. Your leg day moves '
            '${_movesTo(swap, session.scheduleId, inputs.now)}.',
        action: SwapToUpper('Swap to upper day', plan: swap),
      );
    }
    return call(
      'Go easier on legs',
      'Legs are $legs% recovered. $_fewerSets',
      action: lighter('Legs are $legs% recovered'),
    );
  }
  if (trainsUpper(session.focus) && upper != null && upper < briefReadyScore) {
    return call(
      'Go easier today',
      'Upper body is $upper% recovered. $_fewerSets',
      action: lighter('Upper body is $upper% recovered'),
    );
  }
  if (recovery?.deloadSuggested ?? false) {
    return call(
      'Go lighter today',
      'Your training load has built up. A lighter session now pays off.',
    );
  }
  final ready = session.focus == SessionFocus.lower && legs != null
      ? 'Legs are $legs% recovered.'
      : trainsUpper(session.focus) && upper != null
      ? 'Upper body is $upper% recovered.'
      : 'Planned for today.';
  return call('${session.title} today', ready);
}

/// What an easier session means, as the recovery adjustment does it.
const _fewerSets = 'Do fewer sets today, and keep your main lifts to two.';

/// "to tomorrow", or "to Thursday" when the days between are taken.
String _movesTo(DaySwapPlan plan, int scheduleId, DateTime now) {
  for (final m in plan.moves) {
    if (m.id != scheduleId) continue;
    return now.calendarDaysUntil(m.to) == 1
        ? 'to tomorrow'
        : 'to ${_weekdays[m.to.weekday - 1]}';
  }
  return 'to a later day';
}
