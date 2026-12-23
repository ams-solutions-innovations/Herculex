import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_inputs.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_trends.dart';
import 'package:herculex/features/analytics/domain/insights/insight_note.dart';
import 'package:herculex/features/sleep/domain/intelligence/day_exposure.dart';
import 'package:herculex/features/sleep/domain/intelligence/personal_patterns.dart';

final _now = DateTime(2026, 12, 9, 12);
DateTime _day(int daysAgo) => DateTime(2026, 12, 9 - daysAgo);

PersonalPattern _pattern(
  DayExposure exposure, {
  required double effect,
  bool solid = false,
  String first = '2026-10-01',
}) => PersonalPattern(
  exposure: exposure,
  outcome: PatternOutcome.sleepingHr,
  nWith: 9,
  nWithout: 30,
  medianWith: 58,
  medianWithout: 52,
  delta: 6,
  effectMads: effect,
  consistency: 0.8,
  nOnEffectSide: 7,
  pValue: 0.01,
  strength: solid ? PatternStrength.consistent : PatternStrength.emerging,
  firstNightIso: first,
  lastNightIso: '2026-12-09',
  solidStretch: true,
);

/// Sixteen sessions three days apart, heavier after long nights.
DailyBriefInputs _inputs() => DailyBriefInputs(
  now: _now,
  lifts: [
    BriefLift(
      exerciseId: 7,
      name: 'Squat',
      points: [
        for (var i = 0; i < 16; i++)
          (date: _day(45 - 3 * i), value: i.isOdd ? 100 : 105),
      ],
    ),
  ],
  sleep: BriefSleep(
    needHours: 8,
    nights: [
      for (var i = 0; i < 16; i++)
        (date: _day(45 - 3 * i), value: i.isOdd ? 6 : 8),
    ],
  ),
);

void main() {
  test('the lift comes first, then solid before early, three at most', () {
    final inputs = _inputs();
    final notes = composeInsightNotes(
      inputs: inputs,
      trends: const [],
      patterns: [
        _pattern(DayExposure.alcohol, effect: 3),
        _pattern(DayExposure.lateCaffeine, effect: -1, solid: true),
        _pattern(DayExposure.lateMeal, effect: -2, solid: true),
        _pattern(DayExposure.stress, effect: 4, first: '2026-12-01'),
      ],
    );

    expect(notes.patterns.map((n) => n.title), [
      'Sleep → Squat',
      'Late meal → sleeping heart rate',
      'Late caffeine → sleeping heart rate',
    ]);
  });

  test('without a lift link the strongest early pattern still shows', () {
    final notes = composeInsightNotes(
      inputs: DailyBriefInputs(now: _now),
      trends: const [],
      patterns: [
        _pattern(DayExposure.alcohol, effect: 1),
        _pattern(DayExposure.lateMeal, effect: -3),
      ],
    );

    expect(notes.patterns.map((n) => n.id), [
      'sleep-lateMeal-sleepingHr',
      'sleep-alcohol-sleepingHr',
    ]);
  });

  test('trends are found by their key', () {
    final inputs = DailyBriefInputs(
      now: _now,
      restingHr: [
        for (var i = 8; i >= 0; i--) (date: _day(3 * i), value: 60.0 - i),
      ],
    );
    final notes = composeInsightNotes(
      inputs: inputs,
      trends: [
        for (final source in trendSources(inputs))
          ?readTrend(source, TrendRange.weeks4, _now),
      ],
      patterns: const [],
    );

    expect(notes.trends.keys, ['restingHr']);
    expect(notes.trends['restingHr']!.title, 'Resting heart rate');
  });

  test('with nothing to say both are empty', () {
    final notes = composeInsightNotes(
      inputs: DailyBriefInputs(now: _now),
      trends: const [],
      patterns: const [],
    );

    expect(notes.patterns, isEmpty);
    expect(notes.trends, isEmpty);
  });
}
