/// The day's subject in four cards: what's going on, why, what it means, do
/// this.
library;

import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_calls.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_inputs.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_models.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_regions.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_week.dart';
import 'package:herculex/features/sleep/domain/sleep_duration_format.dart';

const _barsShown = 6;
const _shortWeekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

List<StoryCard> buildStory(
  DailyBriefInputs inputs,
  BriefSubject subject,
  List<DailyCall> calls,
  List<Win> wins,
) {
  final todo = StoryCard(
    title: 'Do this today',
    rows: [for (final c in calls) (label: _domain(c.domain), value: c.title)],
    text: calls.isEmpty ? const ['Keep doing what you did.'] : const [],
  );
  final cards = switch (subject.kind) {
    SubjectKind.recovery => _recovery(inputs, calls),
    SubjectKind.sleep => _sleep(inputs, calls),
    SubjectKind.protein => _protein(inputs),
    SubjectKind.win => _win(wins.first),
  };
  if (!inputs.weekStory) return [...cards, todo];

  // Today's numbers, then what the week was; a plan only when there is one.
  final workout = calls
      .where((c) => c.domain == CallDomain.workout)
      .firstOrNull;
  final hasPlan = inputs.training.hasPlan;
  return [
    subject.kind == SubjectKind.recovery
        ? _withRows(cards.first, [
            ?_deepSleep(inputs),
            ?_proteinRow(inputs, ago: 1, label: 'Protein yesterday'),
          ])
        : cards.first,
    ...weekCards(
      inputs,
      subject.kind,
      planRows: hasPlan ? _planRows(inputs, calls) : const [],
      planLine: hasPlan ? workout?.line : null,
    ),
    todo,
  ];
}

StoryCard _withRows(StoryCard card, List<StoryRow> rows) => StoryCard(
  title: card.title,
  text: card.text,
  rows: rows,
  bars: card.bars,
  note: card.note,
);

String _domain(CallDomain domain) => switch (domain) {
  CallDomain.sleep => 'Sleep',
  CallDomain.food => 'Food',
  CallDomain.workout => 'Workout',
};

List<StoryCard> _recovery(DailyBriefInputs inputs, List<DailyCall> calls) {
  final recovery = inputs.recovery!;
  final muscles = [
    for (final region in BodyRegion.values)
      for (final m in region.muscles)
        if ((recovery.scores[m] ?? 100) < 100)
          (label: m, percent: recovery.scores[m]!),
  ]..sort((a, b) => a.percent.compareTo(b.percent));

  final why = <StoryRow>[
    ?_deepSleep(inputs),
    ?_proteinRow(inputs, ago: 1, label: 'Protein yesterday'),
  ];
  return [
    StoryCard(
      title: "What's going on",
      text: [
        'Legs are ${regionScore(recovery.scores, BodyRegion.legs)}% '
            'recovered, upper body '
            '${regionScore(recovery.scores, BodyRegion.upper)}%.',
      ],
      bars: muscles.take(_barsShown).toList(),
      note: 'How recovered each muscle is, from your last 7 days of sets.',
    ),
    StoryCard(
      title: "Why it's slower",
      rows: why,
      text: [
        why.isEmpty
            ? 'The sets you did are still being repaired. That takes a day '
                  'or two.'
            : 'Muscle is rebuilt while you sleep, from the protein you eat.',
      ],
    ),
    _planCard(inputs, calls),
  ];
}

List<StoryCard> _sleep(DailyBriefInputs inputs, List<DailyCall> calls) {
  final sleep = inputs.sleep!;
  final last = sleep.lastNightHours;
  return [
    StoryCard(
      title: "What's going on",
      rows: [
        if (last != null)
          (label: 'Last night', value: formatSleepDuration(last)),
        (label: 'You need', value: formatSleepDuration(sleep.needHours)),
        if (sleep.debtHours >= 0.25)
          (label: 'Behind', value: formatSleepDuration(sleep.debtHours)),
        if (sleep.mood != null) (label: 'It felt', value: sleep.mood!.label),
      ],
    ),
    const StoryCard(
      title: 'Why it matters',
      text: [
        'Short nights slow recovery and make the same weights feel heavier.',
      ],
    ),
    _planCard(inputs, calls),
  ];
}

List<StoryCard> _protein(DailyBriefInputs inputs) {
  final recovery = inputs.recovery;
  final legs = recovery == null
      ? null
      : regionScore(recovery.scores, BodyRegion.legs);
  return [
    StoryCard(
      title: "What's going on",
      rows: [
        ?_proteinRow(inputs, ago: 1, label: 'Yesterday'),
        ?_proteinRow(inputs, ago: 0, label: 'Today so far'),
      ],
    ),
    const StoryCard(
      title: 'Why it matters',
      text: [
        'Muscle is repaired from the protein you eat, most of all in the day '
            'or two after training.',
      ],
    ),
    StoryCard(
      title: 'What it means',
      text: [
        legs != null && legs < briefReadyScore
            ? 'Your legs are $legs% recovered and still need it.'
            : 'A day near your target keeps your training paying off.',
      ],
    ),
  ];
}

List<StoryCard> _win(Win win) => [
  StoryCard(title: 'Well done!', text: [win.line]),
  StoryCard(
    title: 'Why it matters',
    text: [
      switch (win.kind) {
        WinKind.proteinStreak =>
          'Steady protein is what lets your training turn into muscle.',
        WinKind.loggingStreak =>
          'The more days you log, the more the app can tell you about you.',
        WinKind.earlyNights ||
        WinKind.bestSleepWeek => 'Good nights are where recovery happens.',
        WinKind.newBest => 'Getting stronger is the point of the work.',
      },
    ],
  ),
  const StoryCard(
    title: 'What it means',
    text: ['It adds up. The same again tomorrow keeps it going.'],
  ),
];

/// Today and the next days, as they would stand after the suggested swap.
List<StoryRow> _planRows(DailyBriefInputs inputs, List<DailyCall> calls) {
  final swap = calls
      .map((c) => c.action)
      .whereType<SwapToUpper>()
      .firstOrNull
      ?.plan;
  String? titleOn(PlanDay day) {
    if (swap == null) return day.title;
    final arriving = [
      for (final m in swap.moves)
        if (m.to.dateOnly == day.date.dateOnly) m.title,
    ];
    if (arriving.isNotEmpty) return arriving.join(' + ');
    final leaving = swap.moves.any((m) => m.from.dateOnly == day.date.dateOnly);
    return leaving ? null : day.title;
  }

  return [
    for (final day in inputs.training.nextDays.take(3))
      (
        label: day.date.calendarDaysUntil(inputs.now) == 0
            ? 'Today'
            : _shortWeekdays[day.date.weekday - 1],
        value: titleOn(day) ?? 'Rest',
      ),
  ];
}

StoryCard _planCard(DailyBriefInputs inputs, List<DailyCall> calls) {
  final workout = calls
      .where((c) => c.domain == CallDomain.workout)
      .firstOrNull;
  return StoryCard(
    title: 'What it means',
    rows: inputs.training.hasPlan ? _planRows(inputs, calls) : const [],
    text: [
      if (workout != null)
        workout.line
      else
        'Nothing is planned, so there is nothing to change.',
    ],
  );
}

StoryRow? _deepSleep(DailyBriefInputs inputs) {
  final last = inputs.sleep?.lastDeepMin;
  final usual = inputs.sleep?.usualDeepMin;
  if (last == null || usual == null) return null;
  return (
    label: 'Deep sleep last night',
    value:
        '${formatSleepMinutes(last.round())} · usual '
        '${formatSleepMinutes(usual.round())}',
  );
}

StoryRow? _proteinRow(
  DailyBriefInputs inputs, {
  required int ago,
  required String label,
}) {
  final eaten = proteinOn(inputs.food, inputs.now, ago: ago);
  final target = inputs.food?.proteinTargetG ?? 0;
  if (eaten == null || target <= 0) return null;
  return (label: label, value: '${eaten.round()} of ${target.round()} g');
}
