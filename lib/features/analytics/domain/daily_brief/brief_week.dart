/// The story's two middle cards where it sums up the week: what the last 7
/// days were, and how they compare with the 7 before. Only what was logged is
/// said, and nothing is claimed to have caused anything.
library;

import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_inputs.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_models.dart';
import 'package:herculex/features/sleep/domain/sleep_duration_format.dart';
import 'package:herculex/features/sleep/domain/sleep_verdict.dart';

/// Fewer recorded days than this say nothing about a week.
const _minDays = 3;

/// Protein within this share of the target counts, as for a protein streak.
const _proteinHit = 0.95;

/// A nightly average that moved less than this many minutes is level.
const _levelMinutes = 15;

/// A weigh-in this much older than the newest one is "a week before" it.
const _weighInGapMin = 6;
const _weighInGapMax = 14;

/// Sentences on the "What it means" card.
const _sentences = 2;

List<StoryCard> weekCards(
  DailyBriefInputs inputs,
  SubjectKind subject, {
  List<StoryRow> planRows = const [],
  String? planLine,
}) {
  final week = _Week.of(inputs);
  final rows = <StoryRow>[
    if (week.sleep case final hours?) ...[
      (label: 'Sleep', value: '${formatSleepDuration(hours)} a night'),
      (label: 'Short nights', value: '${week.shortNights} of ${week.nights}'),
    ],
    if (week.hasTrained)
      (
        label: 'Training',
        value: week.trainedDays == 0
            ? 'None'
            : '${_count(week.trainedDays, 'day')} · '
                  '${_count(week.sets, 'set')}',
      ),
    if (week.proteinDays >= _minDays)
      (
        label: 'Protein on target',
        value: '${week.proteinHits} of ${week.proteinDays} logged days',
      ),
    if (week.weightChange case final change?)
      (
        label: 'Weight',
        value: _isFlat(change)
            ? 'No change'
            : '${change > 0 ? '+' : '−'}${change.abs().toStringAsFixed(1)} '
                  '${inputs.unit.label}',
      ),
  ];

  final sleep = _sleepSentence(week);
  final training = _trainingSentence(week);
  final protein = week.proteinDays >= _minDays
      ? 'Protein reached your target on ${week.proteinHits} of '
            '${week.proteinDays} logged days.'
      : null;
  final weight = _weightSentence(week, inputs.unit.label);
  final meaning = switch (subject) {
    SubjectKind.sleep => [sleep, training, protein, weight],
    SubjectKind.protein => [protein, weight, training, sleep],
    SubjectKind.recovery ||
    SubjectKind.win => [training, sleep, protein, weight],
  }.nonNulls.take(_sentences).toList();

  return [
    StoryCard(
      title: 'Your last 7 days',
      rows: rows,
      text: rows.isEmpty
          ? const ['Not enough is logged yet to sum up a week.']
          : const [],
    ),
    StoryCard(
      title: 'What it means',
      rows: planRows,
      text: [
        if (meaning.isEmpty)
          'A few more days of logging and this compares weeks.'
        else
          ...meaning,
        ?planLine,
      ],
    ),
  ];
}

String _count(int n, String noun) => '$n $noun${n == 1 ? '' : 's'}';

bool _isFlat(double change) => change.abs() < 0.05;

String? _sleepSentence(_Week week) {
  final now = week.sleep;
  final before = week.sleepBefore;
  if (now == null || before == null) return null;
  final minutes = ((now - before) * 60).round();
  if (minutes.abs() < _levelMinutes) {
    return 'Your sleep held about level with the week before.';
  }
  return 'You slept ${formatSleepMinutes(minutes.abs())} a night '
      '${minutes < 0 ? 'less' : 'more'} than the week before.';
}

String? _trainingSentence(_Week week) {
  final sets = week.sets;
  final before = week.setsBefore;
  if (sets == 0 && before == 0) return null;
  final did = 'You did ${_count(sets, 'set')}';
  if (before == 0) return '$did; none were logged the week before.';
  if (sets == before) return '$did, the same as the week before.';
  return '$did, ${sets > before ? 'up' : 'down'} from $before the week before.';
}

String? _weightSentence(_Week week, String unit) {
  final change = week.weightChange;
  if (change == null) return null;
  if (_isFlat(change)) return 'Your weight held level.';
  return 'Your weight went ${change > 0 ? 'up' : 'down'} '
      '${change.abs().toStringAsFixed(1)} $unit.';
}

/// The numbers behind the two cards. Days 0–6 ago are this week, 7–13 the one
/// before.
class _Week {
  const _Week({
    required this.sleep,
    required this.sleepBefore,
    required this.nights,
    required this.shortNights,
    required this.hasTrained,
    required this.trainedDays,
    required this.sets,
    required this.setsBefore,
    required this.proteinDays,
    required this.proteinHits,
    required this.weightChange,
  });

  factory _Week.of(DailyBriefInputs inputs) {
    bool within(DateTime date, int from, int to) {
      final ago = date.calendarDaysUntil(inputs.now);
      return ago >= from && ago <= to;
    }

    List<double> nightsIn(int from, int to) => [
      for (final n in inputs.sleep?.nights ?? const <DayValue>[])
        if (within(n.date, from, to)) n.value,
    ];
    double? average(List<double> values) => values.length < _minDays
        ? null
        : values.reduce((a, b) => a + b) / values.length;
    int setsIn(int from, int to) => [
      for (final d in inputs.setsByDay)
        if (within(d.date, from, to)) d.value.round(),
    ].fold(0, (a, b) => a + b);

    final nights = nightsIn(0, 6);
    final need = inputs.sleep?.needHours ?? 0;
    final target = inputs.food?.proteinTargetG ?? 0;
    // Today is left out: it is not over yet.
    final food = [
      for (final d in inputs.food?.days ?? const <FoodDay>[])
        if (target > 0 && within(d.date, 1, 7)) d.proteinG,
    ];

    return _Week(
      sleep: average(nights),
      sleepBefore: average(nightsIn(7, 13)),
      nights: nights.length,
      shortNights: nights
          .where((h) => ((need - h) * 60).round() >= sleepShortByMinutes)
          .length,
      hasTrained: inputs.setsByDay.isNotEmpty || inputs.lifts.isNotEmpty,
      trainedDays: inputs.setsByDay.where((d) => within(d.date, 0, 6)).length,
      sets: setsIn(0, 6),
      setsBefore: setsIn(7, 13),
      proteinDays: food.length,
      proteinHits: food.where((g) => g >= target * _proteinHit).length,
      weightChange: _weightChange(inputs),
    );
  }

  /// Nightly averages in hours, null under [_minDays] recorded nights.
  final double? sleep;
  final double? sleepBefore;
  final int nights;
  final int shortNights;

  /// Whether this account trains in the app at all.
  final bool hasTrained;
  final int trainedDays;
  final int sets;
  final int setsBefore;
  final int proteinDays;
  final int proteinHits;

  /// In the user's unit.
  final double? weightChange;
}

/// The newest weigh-in of this week against the newest one about a week
/// before it.
double? _weightChange(DailyBriefInputs inputs) {
  final logs = [...inputs.weight.logs]
    ..sort((a, b) => b.date.compareTo(a.date));
  final latest = logs.firstOrNull;
  if (latest == null || latest.date.calendarDaysUntil(inputs.now) > 6) {
    return null;
  }
  for (final log in logs) {
    final gap = log.date.calendarDaysUntil(latest.date);
    if (gap < _weighInGapMin) continue;
    if (gap > _weighInGapMax) return null;
    return (latest.value - log.value) * inputs.unit.perKg;
  }
  return null;
}
