import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/sleep/domain/sleep_verdict.dart';
import 'package:herculex/features/sleep/domain/sleep_weightlifting_impact.dart';

typedef _Case = ({
  String name,
  SleepVerdictInput input,
  String headline,
  String today,
  String tonight,
  SleepVerdictTone tone,
});

SleepVerdictInput _input({
  int? score = 82,
  double slept = 7.2,
  double need = 7.2,
  double? usual = 6.9,
  double debt = 0,
  LiftingReadinessLevel readiness = LiftingReadinessLevel.normal,
  bool deepPlenty = false,
  String? training,
  String? bedtime = '23:15',
}) => SleepVerdictInput(
  score: score,
  sleptHours: slept,
  needHours: need,
  usualHours: usual,
  debtHours: debt,
  readiness: readiness,
  deepAboveUsual: deepPlenty,
  trainingTitle: training,
  bedtimeText: bedtime,
);

final _cases = <_Case>[
  (
    name: 'a solid night with more than usual and plenty of deep sleep',
    input: _input(deepPlenty: true, training: 'Lower A'),
    headline:
        'A solid night: 18 min more than usual, with plenty of deep sleep.',
    today: "You're recovered. Lower A is a go.",
    tonight: 'Keep it going: bed by 23:15 tonight.',
    tone: SleepVerdictTone.good,
  ),
  (
    name: 'a solid night with no session planned',
    input: _input(usual: 7.2),
    headline: 'A solid night: about as long as usual.',
    today: "You're recovered. Nothing is planned today.",
    tonight: 'Keep it going: bed by 23:15 tonight.',
    tone: SleepVerdictTone.good,
  ),
  (
    name: 'a peak night says go heavy',
    input: _input(
      slept: 8.5,
      need: 8,
      usual: 7.5,
      readiness: LiftingReadinessLevel.peak,
      training: 'Lower A',
    ),
    headline: 'A solid night: 1h more than usual.',
    today: "You're well rested. Go heavy on Lower A.",
    tonight: 'Keep it going: bed by 23:15 tonight.',
    tone: SleepVerdictTone.good,
  ),
  (
    // Phase 1's contradiction rule: never a bare "short night" under a good
    // score.
    name: 'a good score on a short night keeps one story',
    input: _input(
      score: 81,
      slept: 6.5,
      need: 8,
      usual: 6.5,
      readiness: LiftingReadinessLevel.cautious,
      training: 'Upper B',
    ),
    headline: 'Good sleep, but short: 1h 30m under your goal.',
    today: 'Upper B: do one set less per exercise.',
    tonight: 'Make some back: bed by 23:15 tonight.',
    tone: SleepVerdictTone.ok,
  ),
  (
    name: 'an OK night',
    input: _input(
      score: 66,
      slept: 6.6,
      need: 7.5,
      usual: 7.1,
      readiness: LiftingReadinessLevel.cautious,
    ),
    headline: 'An OK night: 30 min less than usual.',
    today: 'Ease back a little today.',
    tonight: 'Make some back: bed by 23:15 tonight.',
    tone: SleepVerdictTone.ok,
  ),
  (
    name: 'a short night',
    input: _input(
      score: 45,
      slept: 5.0,
      need: 8,
      usual: 7.0,
      debt: 3,
      readiness: LiftingReadinessLevel.compromised,
      training: 'Lower A',
    ),
    headline: 'A short night: 3h under your goal.',
    today: 'Go easy on Lower A: cut the volume.',
    tonight: 'Get to bed early: aim for 23:15 tonight.',
    tone: SleepVerdictTone.low,
  ),
  (
    name: 'no usual yet, and no bedtime to suggest',
    input: _input(usual: null, bedtime: null),
    headline: 'A solid night: 7h 12m asleep.',
    today: "You're recovered. Nothing is planned today.",
    tonight: 'Keep your bedtime where it is tonight.',
    tone: SleepVerdictTone.good,
  ),
  (
    name: 'before the score is read, duration alone speaks',
    input: _input(
      score: null,
      slept: 6.0,
      need: 8,
      usual: null,
      readiness: LiftingReadinessLevel.cautious,
      bedtime: null,
    ),
    headline: 'You slept 6h, 2h under your goal.',
    today: 'Ease back a little today.',
    tonight: 'Go to bed a little earlier tonight.',
    tone: SleepVerdictTone.ok,
  ),
];

void main() {
  for (final c in _cases) {
    test(c.name, () {
      final verdict = composeSleepVerdict(c.input);

      expect(verdict.headline, c.headline);
      expect(verdict.whyItMatters, c.today);
      expect(verdict.whatToDo, c.tonight);
      expect(verdict.tone, c.tone);
    });
  }

  test('the training details are offered when there is a use for them', () {
    SleepVerdictAction? actionOf(SleepVerdictInput input) =>
        composeSleepVerdict(input).action;

    expect(actionOf(_input()), isNull);
    expect(
      actionOf(_input(training: 'Lower A')),
      SleepVerdictAction.trainingDetails,
    );
    expect(
      actionOf(_input(readiness: LiftingReadinessLevel.cautious)),
      SleepVerdictAction.trainingDetails,
    );
  });

  test('debt over an hour asks for some of it back on a good night', () {
    expect(
      composeSleepVerdict(_input(debt: 1.8)).whatToDo,
      'Make some back: bed by 23:15 tonight.',
    );
  });
}
