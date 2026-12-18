import 'package:herculex/features/analytics/domain/daily_brief/brief_models.dart';
import 'package:herculex/features/analytics/domain/daily_brief/daily_brief_composer.dart';
import 'package:herculex/features/coach/domain/coach_item.dart';

/// The brief's subject, its three calls and its wins, as coach items.
///
/// A subject ranks above the other sources at the same size of problem, so the
/// day's four-card story keeps leading unless something plainly bigger turns
/// up. A call that is already done drops to the bottom.
List<CoachItem> coachItemsFromBrief(DailyBrief brief) {
  final subject = brief.subject;
  return [
    ?_subjectItem(brief),
    for (final call in brief.calls) _callItem(call),
    for (final win in brief.wins)
      if (win.title != subject?.summary) _winItem(win),
  ];
}

const _doneCallPriority = 5;
const _openCallPriority = 70;
const _winPriority = 40;

CoachItem? _subjectItem(DailyBrief brief) {
  final subject = brief.subject;
  if (subject == null) return null;
  final (domain, priority, cooldown) = switch (subject.kind) {
    SubjectKind.recovery => (CoachDomain.training, 95, 1),
    SubjectKind.sleep => (CoachDomain.sleep, 92, 2),
    SubjectKind.protein => (CoachDomain.food, 75, 2),
    SubjectKind.win => (_winDomain(brief, subject), _winPriority + 5, 3),
  };
  return CoachItem(
    id: 'brief:subject:${subject.kind.name}',
    domain: domain,
    kind: subject.kind == SubjectKind.win ? CoachKind.win : CoachKind.subject,
    priority: priority,
    certainty: CoachCertainty.measured,
    headline: subject.headline,
    body: subject.summary,
    cooldownKey: 'brief:subject:${subject.kind.name}',
    cooldownDays: cooldown,
    hasStory: brief.story.isNotEmpty,
  );
}

CoachDomain _winDomain(DailyBrief brief, BriefSubject subject) {
  for (final win in brief.wins) {
    if (win.title == subject.summary) return _winKindDomain(win.kind);
  }
  return CoachDomain.body;
}

CoachDomain _winKindDomain(WinKind kind) => switch (kind) {
  WinKind.proteinStreak || WinKind.loggingStreak => CoachDomain.food,
  WinKind.earlyNights || WinKind.bestSleepWeek => CoachDomain.sleep,
  WinKind.newBest => CoachDomain.training,
};

CoachItem _callItem(DailyCall call) {
  final domain = switch (call.domain) {
    CallDomain.sleep => CoachDomain.sleep,
    CallDomain.food => CoachDomain.food,
    CallDomain.workout => CoachDomain.training,
  };
  return CoachItem(
    id: 'brief:call:${call.domain.name}',
    domain: domain,
    kind: CoachKind.tip,
    priority: call.done ? _doneCallPriority : _openCallPriority,
    certainty: CoachCertainty.measured,
    headline: call.title,
    body: call.line,
    action: CoachBriefAction(call.action),
    cooldownKey: 'brief:call:${call.domain.name}',
    // A call is the same job until it is done; hiding it would lose it.
    cooldownDays: 1,
    done: call.done,
  );
}

CoachItem _winItem(Win win) => CoachItem(
  id: 'brief:win:${win.kind.name}',
  domain: _winKindDomain(win.kind),
  kind: CoachKind.win,
  priority: _winPriority,
  certainty: CoachCertainty.measured,
  headline: win.title,
  body: win.line,
  cooldownKey: 'brief:win:${win.kind.name}',
  cooldownDays: 7,
);
