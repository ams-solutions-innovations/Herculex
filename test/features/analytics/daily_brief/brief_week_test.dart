import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_inputs.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_models.dart';
import 'package:herculex/features/analytics/domain/daily_brief/daily_brief_composer.dart';

import 'brief_fixtures.dart';

/// A short week after a longer one, with training and food logged, and no
/// plan at all.
DailyBriefInputs _inputs({
  bool weekStory = true,
  BriefTraining plan = const BriefTraining(),
  List<DayValue>? sets,
  List<double>? hours,
}) => DailyBriefInputs(
  now: now,
  weekStory: weekStory,
  sleep: BriefSleep(
    needHours: 8,
    debtHours: 9,
    lastNightHours: 4.3,
    nights: [
      for (var i = 0; i < 14; i++)
        day(i, i < 7 ? (hours == null ? 6 : hours[i]) : 6.75),
    ],
    bedBy: DateTime(2026, 12, 14, 21, 20),
  ),
  food: BriefFood(
    proteinTargetG: 160,
    days: [
      (date: ago(1), proteinG: 96),
      for (var i = 2; i < 7; i++) (date: ago(i), proteinG: 160),
    ],
  ),
  training: plan,
  setsByDay:
      sets ?? [day(1, 12), day(3, 18), day(5, 12), day(8, 20), day(10, 20)],
  weight: BriefWeight(logs: [day(0, 80), day(7, 80.4)]),
);

List<String> _rows(StoryCard card) => [
  for (final r in card.rows) '${r.label}: ${r.value}',
];

void main() {
  test('the second card is what the last 7 days actually were', () {
    final story = composeDailyBrief(_inputs()).story;

    expect(
      [for (final c in story) c.title],
      ["What's going on", 'Your last 7 days', 'What it means', 'Do this today'],
    );
    expect(_rows(story[1]), [
      'Sleep: 6h a night',
      'Short nights: 7 of 7',
      'Training: 3 days · 42 sets',
      'Protein on target: 5 of 6 logged days',
      'Weight: −0.4 kg',
    ]);
  });

  test(
    'what it means compares the weeks and never mentions a missing plan',
    () {
      final card = composeDailyBrief(_inputs()).story[2];

      expect(card.text, [
        'You slept 45 min a night less than the week before.',
        'You did 42 sets, up from 40 the week before.',
      ]);
      expect(card.rows, isEmpty);
      expect(card.text.join(), isNot(contains('planned')));
    },
  );

  test('a week like the one before is called level', () {
    final card = composeDailyBrief(
      _inputs(sets: [day(1, 20), day(8, 20)]),
    ).story[2];

    expect(card.text.last, 'You did 20 sets, the same as the week before.');
  });

  test('with a plan, its next days are still shown', () {
    final story = composeDailyBrief(_inputs(plan: training)).story;

    expect(_rows(story[2]).first, startsWith('Today: '));
  });

  test('nothing to compare yet is said plainly', () {
    final story = composeDailyBrief(
      DailyBriefInputs(
        now: now,
        weekStory: true,
        sleep: BriefSleep(
          needHours: 8,
          debtHours: 4,
          lastNightHours: 4,
          nights: [day(0, 4)],
        ),
      ),
    ).story;

    expect(story[1].rows, isEmpty);
    expect(story[1].text, ['Not enough is logged yet to sum up a week.']);
    expect(story[2].text, [
      'A few more days of logging and this compares weeks.',
    ]);
  });

  test('without the week story the cards are as before', () {
    final story = composeDailyBrief(_inputs(weekStory: false)).story;

    expect(story[1].title, 'Why it matters');
    expect(story[2].text, [
      'Nothing is planned, so there is nothing to change.',
    ]);
  });

  test('a night is short from half an hour under the goal, as on Sleep', () {
    final story = composeDailyBrief(
      // 10, 29 and 30 minutes under an 8 h goal, then four full nights.
      _inputs(hours: [8 - 10 / 60, 8 - 29 / 60, 7.5, 8, 8, 8, 8]),
    ).story;

    expect(_rows(story[1]), contains('Short nights: 1 of 7'));
  });
}
