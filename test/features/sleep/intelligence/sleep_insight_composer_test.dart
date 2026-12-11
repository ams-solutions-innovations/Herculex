import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/sleep/domain/intelligence/day_exposure.dart';
import 'package:herculex/features/sleep/domain/intelligence/hrv_trend.dart';
import 'package:herculex/features/sleep/domain/intelligence/intelligence_params.dart';
import 'package:herculex/features/sleep/domain/intelligence/metric_deviation.dart';
import 'package:herculex/features/sleep/domain/intelligence/night_features.dart';
import 'package:herculex/features/sleep/domain/intelligence/personal_patterns.dart';
import 'package:herculex/features/sleep/domain/intelligence/research_notes.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_claim_guard.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_debt.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_insight.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_insight_composer.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_rhythm.dart';
import 'package:herculex/features/sleep/domain/intelligence/strain_assessment.dart';
import 'package:herculex/features/weekly_report/domain/causal_language_guard.dart';

const _night = NightFeatures(dateIso: '2026-12-08', totalSleepMin: 420);

MetricDeviation _dev(
  SleepMetric metric,
  DeviationStatus status, {
  double? value,
  ({double low, double high})? range,
  int until = 0,
}) => MetricDeviation(
  metric: metric,
  status: status,
  value: value,
  usualRange: range,
  nightsUntilReady: until,
);

const _steady = StrainAssessment(
  level: StrainLevel.steady,
  systems: {},
  strainNightsInWindow: 0,
  drivers: [],
  possibleContributors: {},
);

const _noHrv = HrvTrend(status: HrvTrendStatus.insufficient, series: []);

SleepDebtResult _debt(double hours, [double weekAgo = 0]) => SleepDebtResult(
  debtHours: hours,
  debtHoursWeekAgo: weekAgo,
  series: const [],
  missingNights: 0,
);

PersonalPattern _pattern(
  DayExposure exposure, {
  PatternOutcome outcome = PatternOutcome.totalSleep,
  double delta = -40,
}) => PersonalPattern(
  exposure: exposure,
  outcome: outcome,
  nWith: 9,
  nWithout: 40,
  medianWith: 400,
  medianWithout: 440,
  delta: delta,
  effectMads: 1.2,
  consistency: 0.8,
  nOnEffectSide: 7,
  pValue: 0.01,
  strength: PatternStrength.consistent,
);

List<SleepInsight> _compose({
  NightFeatures? night = _night,
  List<MetricDeviation> deviations = const [],
  StrainAssessment strain = _steady,
  HrvTrend hrv = _noHrv,
  SleepRhythm rhythm = const SleepRhythm(),
  SleepDebtResult? debt,
  List<PersonalPattern> patterns = const [],
  Set<DayExposure> dayBefore = const {},
  bool use24h = true,
}) => composeInsights(
  night: night,
  deviations: deviations,
  strain: strain,
  hrv: hrv,
  rhythm: rhythm,
  debt: debt ?? _debt(0),
  patterns: patterns,
  dayBefore: dayBefore,
  needHours: 8,
  use24h: use24h,
);

SleepInsight _only(List<SleepInsight> all, InsightKind kind) =>
    all.singleWhere((i) => i.kind == kind);

StrainAssessment _strain({
  StrainLevel level = StrainLevel.strain,
  Set<DayExposure> contributors = const {},
  int nights = 1,
}) => StrainAssessment(
  level: level,
  systems: const {StrainSystem.cardiac, StrainSystem.respiratory},
  strainNightsInWindow: nights,
  drivers: [
    _dev(
      SleepMetric.sleepingHr,
      DeviationStatus.high,
      value: 61,
      range: (low: 52, high: 58),
    ),
    _dev(
      SleepMetric.respRate,
      DeviationStatus.high,
      value: 16.4,
      range: (low: 13.8, high: 15.2),
    ),
  ],
  possibleContributors: contributors,
);

void main() {
  group('strain', () {
    test("lists yesterday's alcohol", () {
      final i = _only(
        _compose(
          strain: _strain(contributors: {DayExposure.alcohol}),
          dayBefore: {DayExposure.alcohol},
        ),
        InsightKind.strain,
      );

      expect(i.title, 'Your body worked harder overnight');
      expect(
        i.body,
        'Heart rate/HRV and breathing moved away from your usual together '
        'last night. Yesterday: alcohol.',
      );
      expect(i.certainty, InsightCertainty.possibility);
      expect(i.priority, 90);
      expect(
        i.suggestion,
        "Keep today's training easy and protect tonight's sleep.",
      );
      expect(i.research?.id, 'strain');
      expect(i.evidence, [
        'Sleeping heart rate 61 bpm, usual 52–58 bpm',
        'Breathing rate 16.4 breaths/min, usual 13.8–15.2 breaths/min',
      ]);
    });

    test('persistent strain says which night and outranks the rest', () {
      final i = _only(
        _compose(
          strain: _strain(
            level: StrainLevel.persistent,
            nights: 2,
            contributors: {DayExposure.hardSession, DayExposure.stress},
          ),
        ),
        InsightKind.strain,
      );

      expect(i.priority, 100);
      expect(i.body, contains(' This is night 2 of the last 3.'));
      expect(i.body, endsWith(' Yesterday: hard session, stressful day.'));
    });

    test('persistent strain with nothing to point at says to take it easy', () {
      final i = _only(
        _compose(strain: _strain(level: StrainLevel.persistent, nights: 3)),
        InsightKind.strain,
      );

      expect(
        i.body,
        endsWith(
          ' If you also feel run down, it may be the start of a cold; an '
          'easy day costs little.',
        ),
      );
    });

    test('one metric off is not strain', () {
      final all = _compose(
        strain: const StrainAssessment(
          level: StrainLevel.single,
          systems: {StrainSystem.cardiac},
          strainNightsInWindow: 0,
          drivers: [],
          possibleContributors: {},
        ),
      );

      expect(all.where((i) => i.kind == InsightKind.strain), isEmpty);
    });
  });

  group('last night', () {
    test('a metric outside the usual range is stated as measured', () {
      final all = _compose(
        deviations: [
          _dev(
            SleepMetric.totalSleep,
            DeviationStatus.low,
            value: 348,
            range: (low: 396, high: 474),
          ),
          _dev(
            SleepMetric.hrv,
            DeviationStatus.low,
            value: math.log(48),
            range: (low: math.log(55), high: math.log(75)),
          ),
          _dev(SleepMetric.spo2, DeviationStatus.normal),
        ],
      );

      final sleep = all.singleWhere((i) => i.id == 'lastNight-totalSleep');
      expect(sleep.title, 'Total sleep ran low');
      expect(sleep.body, '5.8 h vs your usual 6.6–7.9 h.');
      expect(sleep.certainty, InsightCertainty.measured);
      expect(sleep.priority, 70);

      final hrv = all.singleWhere((i) => i.id == 'lastNight-hrv');
      expect(hrv.title, 'HRV ran low');
      expect(hrv.body, '48 ms vs your usual 55–75 ms.');

      expect(all.where((i) => i.kind == InsightKind.lastNight), hasLength(2));
    });

    test('no night, no night insights', () {
      final all = _compose(
        night: null,
        deviations: [
          _dev(
            SleepMetric.sleepingHr,
            DeviationStatus.high,
            value: 61,
            range: (low: 52, high: 58),
          ),
        ],
      );

      expect(all.where((i) => i.kind == InsightKind.lastNight), isEmpty);
    });
  });

  group('sleep debt', () {
    test('a big debt says how it built up', () {
      final i = _only(_compose(debt: _debt(3.2, 1.0)), InsightKind.debt);

      expect(i.title, 'About 3.2 h of sleep debt');
      expect(
        i.body,
        'Built over the last 14 nights, up from 1.0 h a week ago.',
      );
      expect(i.priority, 80);
      expect(i.research?.id, 'debt');
      expect(
        i.suggestion,
        'A few nights of 30–45 extra minutes clear it faster than one long '
        'lie-in.',
      );
    });

    test('a smaller debt ranks lower, and shrinking debt is not "up from"', () {
      final i = _only(_compose(debt: _debt(1.0, 2.5)), InsightKind.debt);

      expect(i.priority, 60);
      expect(i.body, 'Built over the last 14 nights.');
    });

    test('half an hour or less is not worth a card', () {
      expect(_compose(debt: _debt(0.5)), isEmpty);
    });
  });

  group('HRV trend', () {
    SleepInsight hrv(HrvTrendStatus status) => _only(
      _compose(
        hrv: HrvTrend(status: status, series: const []),
      ),
      InsightKind.hrvTrend,
    );

    test('below the range, steady', () {
      final i = hrv(HrvTrendStatus.belowRangeNarrowing);
      expect(
        i.body,
        'Your 7-night HRV average is below your normal range and unusually '
        'steady. In athletes this often goes with accumulated fatigue.',
      );
      expect(i.priority, 65);
      expect(i.suggestion, 'Consider a lighter few days.');
      expect(i.certainty, InsightCertainty.pattern);
    });

    test('below the range, swinging', () {
      expect(
        hrv(HrvTrendStatus.belowRangeUnstable).body,
        'Your 7-night HRV average is below your normal range and swinging '
        'more than usual, which often follows late nights, alcohol, travel '
        'or getting ill.',
      );
    });

    test('below the range', () {
      expect(
        hrv(HrvTrendStatus.belowRange).body,
        'Your 7-night HRV average is below your normal range.',
      );
    });

    test('above the range is good news', () {
      final i = hrv(HrvTrendStatus.aboveRange);
      expect(
        i.body,
        'Your 7-night HRV average is above your normal range, often a sign '
        'training is landing well.',
      );
      expect(i.priority, 40);
      expect(i.suggestion, isNull);
    });

    test('within the range or too little data says nothing', () {
      expect(
        _compose(
          hrv: const HrvTrend(status: HrvTrendStatus.withinRange, series: []),
        ),
        isEmpty,
      );
      expect(_compose(), isEmpty);
    });
  });

  group('patterns', () {
    test('a worse pattern states the difference and offers the next step', () {
      final i = _only(
        _compose(patterns: [_pattern(DayExposure.alcohol)]),
        InsightKind.pattern,
      );

      expect(i.title, 'Alcohol and your total sleep');
      expect(
        i.body,
        'On your 9 nights after alcohol, your total sleep was 40 min lower '
        'than on your other nights (7 of 9).',
      );
      expect(i.certainty, InsightCertainty.pattern);
      expect(i.priority, 60);
      expect(
        i.suggestion,
        'Keep drinks earlier in the evening, and skip them before hard '
        'training days.',
      );
      expect(i.trialExposure, DayExposure.alcohol);
    });

    test('a better pattern gets no advice and no trial', () {
      final i = _only(
        _compose(patterns: [_pattern(DayExposure.hardSession, delta: 30)]),
        InsightKind.pattern,
      );

      expect(i.body, contains('30 min higher'));
      expect(i.suggestion, isNull);
      expect(i.trialExposure, isNull);
    });

    test('bedtime reads later or earlier', () {
      final later = _only(
        _compose(
          patterns: [
            _pattern(
              DayExposure.lateSession,
              outcome: PatternOutcome.bedtime,
              delta: 35,
            ),
          ],
        ),
        InsightKind.pattern,
      );

      expect(later.body, contains('your bedtime was 35 min later than'));
    });

    test('stage numbers are called estimates', () {
      final i = _only(
        _compose(
          patterns: [
            _pattern(
              DayExposure.alcohol,
              outcome: PatternOutcome.rem,
              delta: -12,
            ),
          ],
        ),
        InsightKind.pattern,
      );

      expect(i.body, endsWith(' Stage numbers are estimates.'));
    });

    test('a pattern about yesterday outranks other patterns', () {
      final all = _compose(
        patterns: [
          _pattern(DayExposure.lateCaffeine),
          _pattern(DayExposure.alcohol),
        ],
        dayBefore: {DayExposure.alcohol},
      );

      final patterns = all.where((i) => i.kind == InsightKind.pattern).toList();
      expect(patterns.first.id, 'pattern-alcohol-totalSleep');
      expect(patterns.first.priority, 75);
      expect(patterns.last.priority, 60);
    });

    test('the caffeine cut-off follows the usual bedtime and the clock', () {
      final rhythm = SleepRhythm(usualBedtimeMinute: 23 * 60);
      final p = [_pattern(DayExposure.lateCaffeine)];

      expect(
        _only(
          _compose(patterns: p, rhythm: rhythm),
          InsightKind.pattern,
        ).suggestion,
        'Set your caffeine cut-off at 14:00.',
      );
      expect(
        _only(
          _compose(patterns: p, rhythm: rhythm, use24h: false),
          InsightKind.pattern,
        ).suggestion,
        'Set your caffeine cut-off at 2:00 PM.',
      );
    });

    test('pattern sentences pass the causal language guard', () {
      final sentences = <String>[];
      for (final exposure in DayExposure.values) {
        for (final outcome in PatternOutcome.values) {
          for (final delta in [-30.0, 30.0]) {
            final i = _only(
              _compose(
                patterns: [_pattern(exposure, outcome: outcome, delta: delta)],
              ),
              InsightKind.pattern,
            );
            sentences.addAll([i.title, i.body, ...i.evidence]);
          }
        }
      }

      expect(CausalLanguageGuard.firstViolation(sentences), isNull);
    });
  });

  group('rhythm', () {
    test('a moving bedtime is measured, with a way to fix it', () {
      final i = _only(
        _compose(rhythm: const SleepRhythm(bedtimeSdMin: 52.4)),
        InsightKind.rhythm,
      );

      expect(
        i.body,
        'Your bedtime moved by about ±52 min over the last two weeks.',
      );
      expect(i.priority, 50);
      expect(i.certainty, InsightCertainty.measured);
      expect(
        i.suggestion,
        'Keep bedtime within 30 minutes, weekends included.',
      );
      expect(i.research?.id, 'regularity');
    });

    test('a weekend shift of an hour or more is called out', () {
      final i = _only(
        _compose(rhythm: const SleepRhythm(weekendShiftMin: 95)),
        InsightKind.rhythm,
      );

      expect(
        i.body,
        'Your weekend sleep is shifted by about 1.6 h compared with weekdays.',
      );
    });

    test('a steady rhythm says nothing', () {
      expect(
        _compose(
          rhythm: const SleepRhythm(bedtimeSdMin: 20, weekendShiftMin: 30),
        ),
        isEmpty,
      );
    });
  });

  group('calibrating', () {
    final calibrating = [
      _dev(SleepMetric.sleepingHr, DeviationStatus.calibrating, until: 9),
      _dev(SleepMetric.hrv, DeviationStatus.calibrating, until: 11),
      _dev(SleepMetric.respRate, DeviationStatus.calibrating, until: 9),
      _dev(SleepMetric.spo2, DeviationStatus.missing),
    ];

    test('a calibrating user gets the notice and no vitals insights', () {
      final all = _compose(deviations: calibrating);

      expect(all, hasLength(1));
      expect(all.single.kind, InsightKind.calibrating);
      expect(all.single.priority, 10);
      expect(
        all.single.body,
        'Learning your normal: 11 more nights before heart rate, HRV and '
        'breathing are judged.',
      );
    });

    test('nothing to learn, nothing said', () {
      expect(
        _compose(deviations: [_dev(SleepMetric.hrv, DeviationStatus.normal)]),
        isEmpty,
      );
    });
  });

  test('insights are sorted by priority', () {
    final all = _compose(
      deviations: [
        _dev(
          SleepMetric.totalSleep,
          DeviationStatus.low,
          value: 348,
          range: (low: 396, high: 474),
        ),
        _dev(SleepMetric.hrv, DeviationStatus.calibrating, until: 3),
      ],
      strain: _strain(),
      debt: _debt(3),
      hrv: const HrvTrend(status: HrvTrendStatus.belowRange, series: []),
      patterns: [_pattern(DayExposure.alcohol)],
      rhythm: const SleepRhythm(bedtimeSdMin: 60),
    );

    final priorities = all.map((i) => i.priority).toList();
    expect([...priorities]..sort((a, b) => b.compareTo(a)), priorities);
    expect(all.first.kind, InsightKind.strain);
    expect(all.last.kind, InsightKind.calibrating);
  });

  test('every template passes the claim guard', () {
    final texts = <String>[
      for (final n in researchNotes) ...[n.text, n.source],
    ];
    void collect(List<SleepInsight> insights) {
      for (final i in insights) {
        texts.addAll(i.texts);
      }
    }

    for (final level in [StrainLevel.strain, StrainLevel.persistent]) {
      for (final contributors in [
        <DayExposure>{},
        {...DayExposure.values},
      ]) {
        collect(
          _compose(
            strain: _strain(level: level, contributors: contributors),
          ),
        );
      }
    }
    collect(
      _compose(
        deviations: [
          for (final m in SleepMetric.values)
            for (final s in [DeviationStatus.high, DeviationStatus.low])
              _dev(m, s, value: 3.5, range: (low: 3, high: 4)),
        ],
      ),
    );
    for (final status in HrvTrendStatus.values) {
      collect(
        _compose(
          hrv: HrvTrend(status: status, series: const []),
        ),
      );
    }
    collect(_compose(debt: _debt(3, 1)));
    collect(_compose(debt: _debt(1, 2)));
    collect(
      _compose(
        rhythm: const SleepRhythm(bedtimeSdMin: 90, weekendShiftMin: 120),
      ),
    );
    collect(
      _compose(
        deviations: [
          _dev(SleepMetric.hrv, DeviationStatus.calibrating, until: 5),
        ],
      ),
    );
    for (final exposure in DayExposure.values) {
      for (final outcome in PatternOutcome.values) {
        for (final delta in [-30.0, 30.0]) {
          collect(
            _compose(
              patterns: [_pattern(exposure, outcome: outcome, delta: delta)],
              rhythm: SleepRhythm(usualBedtimeMinute: 23 * 60),
            ),
          );
        }
      }
    }

    expect(texts, isNotEmpty);
    expect(SleepClaimGuard.firstViolation(texts), isNull);
  });
}
