import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/sleep/domain/intelligence/day_exposure.dart';
import 'package:herculex/features/sleep/domain/intelligence/hrv_trend.dart';
import 'package:herculex/features/sleep/domain/intelligence/iso_day.dart';
import 'package:herculex/features/sleep/domain/intelligence/night_features.dart';
import 'package:herculex/features/sleep/domain/intelligence/personal_patterns.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_claim_guard.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_debt.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_insight.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_insight_composer.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_rhythm.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_trial.dart';
import 'package:herculex/features/sleep/domain/intelligence/strain_assessment.dart';
import 'package:herculex/features/weekly_report/domain/causal_language_guard.dart';

const _start = '2026-12-01';

SleepTrial _trial({
  DayExposure avoid = DayExposure.alcohol,
  PatternOutcome outcome = PatternOutcome.totalSleep,
}) => SleepTrial(id: 't1', avoid: avoid, outcome: outcome, startIso: _start);

/// 28 nights before the start at [before] minutes, then ten trial nights:
/// [during] on the nights in [kept], [exposed] minutes on the others.
({List<NightFeatures> nights, Map<String, Set<DayExposure>> exposures}) _data({
  double before = 400,
  double during = 460,
  double exposed = 300,
  Set<int> exposedNights = const {},
  int beforeCount = 28,
  Set<int> unloggedNights = const {},
}) {
  final nights = <NightFeatures>[];
  final exposures = <String, Set<DayExposure>>{};
  for (var i = beforeCount; i >= 1; i--) {
    final iso = addIsoDays(_start, -i);
    nights.add(NightFeatures(dateIso: iso, totalSleepMin: before));
    exposures[iso] = const {};
  }
  for (var i = 0; i < 10; i++) {
    final iso = addIsoDays(_start, i);
    final isExposed = exposedNights.contains(i);
    nights.add(
      NightFeatures(dateIso: iso, totalSleepMin: isExposed ? exposed : during),
    );
    if (!unloggedNights.contains(i)) {
      exposures[iso] = isExposed ? {DayExposure.alcohol} : const {};
    }
  }
  return (nights: nights, exposures: exposures);
}

TrialResult _evaluate(
  ({List<NightFeatures> nights, Map<String, Set<DayExposure>> exposures}) d,
  String asOf, {
  SleepTrial? trial,
}) => evaluateTrial(trial ?? _trial(), d.nights, d.exposures, asOfIso: asOf);

void main() {
  group('evaluating a trial', () {
    test('a kept trial reports the change in the outcome', () {
      final r = _evaluate(_data(), '2026-12-10');

      expect(r.status, TrialStatus.done);
      expect(r.nightsDone, 10);
      expect(r.nightsKept, 10);
      expect(r.medianBefore, 400);
      expect(r.medianDuring, 460);
      expect(r.delta, 60);
    });

    test("nights with the exposure don't count as kept", () {
      final r = _evaluate(_data(exposedNights: {2, 5, 7}), '2026-12-10');

      expect(r.status, TrialStatus.done);
      expect(r.nightsKept, 7);
      // The three exposed nights (300 min) are left out of "during".
      expect(r.medianDuring, 460);
      expect(r.delta, 60);
    });

    test('nights with no logged day are not kept', () {
      final r = _evaluate(_data(unloggedNights: {0, 1, 2}), '2026-12-10');

      expect(r.nightsKept, 7);
      expect(r.status, TrialStatus.done);
    });

    test('fewer than half kept is abandoned', () {
      final r = _evaluate(
        _data(exposedNights: {0, 1, 2, 3, 4, 5}),
        '2026-12-10',
      );

      expect(r.nightsKept, 4);
      expect(r.status, TrialStatus.abandoned);
    });

    test('exactly half kept is still done', () {
      final r = _evaluate(_data(exposedNights: {0, 1, 2, 3, 4}), '2026-12-10');

      expect(r.nightsKept, 5);
      expect(r.status, TrialStatus.done);
    });

    test('it is abandoned as soon as half can no longer be kept', () {
      // Six exposed nights out of the first six: at most four can be kept.
      final r = _evaluate(
        _data(exposedNights: {0, 1, 2, 3, 4, 5}),
        '2026-12-06',
      );

      expect(r.nightsDone, 6);
      expect(r.status, TrialStatus.abandoned);
    });

    test('a running trial counts its nights', () {
      final r = _evaluate(_data(), '2026-12-04');

      expect(r.status, TrialStatus.running);
      expect(r.nightsDone, 4);
      expect(r.nightsKept, 4);
      expect(r.medianDuring, 460);
    });

    test('a trial that starts tonight has no nights yet', () {
      final r = _evaluate(_data(), '2026-11-30');

      expect(r.status, TrialStatus.running);
      expect(r.nightsDone, 0);
      expect(r.nightsKept, 0);
      expect(r.medianDuring, isNull);
      expect(r.delta, isNull);
    });

    test('nights after the last trial night do not count', () {
      final r = _evaluate(_data(), '2026-12-20');

      expect(r.status, TrialStatus.done);
      expect(r.nightsDone, 10);
    });

    test('too few recorded nights leave the change empty', () {
      final r = _evaluate(_data(beforeCount: 3), '2026-12-10');

      expect(r.status, TrialStatus.done);
      expect(r.medianBefore, isNull);
      expect(r.delta, isNull);
    });

    test('only the 28 nights before the start are the comparison', () {
      final d = _data();
      // A night 40 days back would drag the median if it were counted.
      final far = [
        for (var i = 29; i <= 60; i++)
          NightFeatures(dateIso: addIsoDays(_start, -i), totalSleepMin: 100),
      ];
      final r = evaluateTrial(
        _trial(),
        [...far, ...d.nights],
        d.exposures,
        asOfIso: '2026-12-10',
      );

      expect(r.medianBefore, 400);
    });

    test('bedtime is compared in the same frame before and during', () {
      DateTime at(String iso, int hour, int minute) {
        final day = parseIsoDay(iso);
        return DateTime(day.year, day.month, day.day, hour, minute);
      }

      final d = _data();
      final nights = [
        for (final n in d.nights)
          NightFeatures(
            dateIso: n.dateIso,
            totalSleepMin: n.totalSleepMin,
            bedtime: at(
              addIsoDays(n.dateIso, -1),
              n.dateIso.compareTo(_start) < 0 ? 23 : 22,
              n.dateIso.compareTo(_start) < 0 ? 30 : 30,
            ),
          ),
      ];
      final r = evaluateTrial(
        _trial(outcome: PatternOutcome.bedtime),
        nights,
        d.exposures,
        asOfIso: '2026-12-10',
      );

      // An hour earlier during the trial than before it.
      expect(r.delta, -60);
    });
  });

  group('the trial itself', () {
    test('it survives a round trip through JSON', () {
      final back = SleepTrial.fromJson(_trial().toJson());

      expect(back, isNotNull);
      expect(back!.id, 't1');
      expect(back.avoid, DayExposure.alcohol);
      expect(back.outcome, PatternOutcome.totalSleep);
      expect(back.startIso, _start);
      expect(back.nights, 10);
      expect(back.endIso, '2026-12-10');
    });

    test('malformed JSON is no trial', () {
      for (final bad in <Object?>[
        null,
        'x',
        <String, Object?>{},
        {'id': 't', 'avoid': 'nope', 'outcome': 'totalSleep', 'start': _start},
        {'id': 't', 'avoid': 'alcohol', 'outcome': 'nope', 'start': _start},
        {'id': 't', 'avoid': 'alcohol', 'outcome': 'totalSleep', 'start': 7},
        {
          'id': 't',
          'avoid': 'alcohol',
          'outcome': 'totalSleep',
          'start': 'soon',
        },
      ]) {
        expect(SleepTrial.fromJson(bad), isNull, reason: '$bad');
      }
    });

    test('only what a person can choose to skip is offered', () {
      expect(DayExposure.alcohol.canAvoid, isTrue);
      expect(DayExposure.lateCaffeine.canAvoid, isTrue);
      expect(DayExposure.lateMeal.canAvoid, isTrue);
      expect(DayExposure.trainingDay.canAvoid, isFalse);
      expect(DayExposure.heavyLowerBody.canAvoid, isFalse);
      expect(DayExposure.lutealPhase.canAvoid, isFalse);
      expect(DayExposure.unwell.canAvoid, isFalse);
    });
  });

  group('the trial insight', () {
    TrialProgress progress(TrialResult result, {SleepTrial? trial}) =>
        TrialProgress(trial: trial ?? _trial(), result: result);

    const running = TrialResult(
      status: TrialStatus.running,
      nightsDone: 4,
      nightsKept: 4,
    );

    test('a running trial says which night it is', () {
      final i = composeTrialInsight(progress(running));

      expect(i.kind, InsightKind.trial);
      expect(i.priority, 85);
      expect(i.body, 'Trial: no alcohol, night 4 of 10.');
      expect(i.evidence, ['Kept 4 of 4 nights so far.']);
    });

    test('a trial that has not begun says it starts soon', () {
      final i = composeTrialInsight(
        progress(
          const TrialResult(
            status: TrialStatus.running,
            nightsDone: 0,
            nightsKept: 0,
          ),
        ),
      );

      expect(i.body, 'Starts soon: no alcohol for 10 nights.');
      expect(i.evidence, isEmpty);
    });

    test('a finished trial reports the change', () {
      final i = composeTrialInsight(
        progress(
          const TrialResult(
            status: TrialStatus.done,
            nightsDone: 10,
            nightsKept: 9,
            medianDuring: 460,
            medianBefore: 400,
            delta: 60,
          ),
        ),
      );

      expect(i.priority, 95);
      expect(
        i.body,
        'Over 9 nights without alcohol, your total sleep was 60 min better '
        'than the 4 weeks before.',
      );
      expect(i.evidence, [
        'Median 460 min on those nights, 400 min in the 4 weeks before',
        'A trial this short is a small sample, and other things may have '
            'changed too.',
      ]);
    });

    test('a change in the wrong direction says worse', () {
      final i = composeTrialInsight(
        progress(
          const TrialResult(
            status: TrialStatus.done,
            nightsDone: 10,
            nightsKept: 10,
            medianDuring: 380,
            medianBefore: 400,
            delta: -20,
          ),
        ),
      );

      expect(i.body, contains('20 min worse'));
    });

    test('a lower resting heart rate is better, and bedtime is earlier', () {
      final hr = composeTrialInsight(
        progress(
          const TrialResult(
            status: TrialStatus.done,
            nightsDone: 10,
            nightsKept: 10,
            medianDuring: 54,
            medianBefore: 58,
            delta: -4,
          ),
          trial: _trial(outcome: PatternOutcome.sleepingHr),
        ),
      );
      expect(hr.body, contains('sleeping heart rate was 4 bpm better'));

      final bed = composeTrialInsight(
        progress(
          const TrialResult(
            status: TrialStatus.done,
            nightsDone: 10,
            nightsKept: 10,
            medianDuring: -25,
            medianBefore: 0,
            delta: -25,
          ),
          trial: _trial(outcome: PatternOutcome.bedtime),
        ),
      );
      expect(bed.body, contains('bedtime was 25 min earlier'));
    });

    test('no change worth a number says about the same', () {
      final i = composeTrialInsight(
        progress(
          const TrialResult(
            status: TrialStatus.done,
            nightsDone: 10,
            nightsKept: 10,
            medianDuring: 400.2,
            medianBefore: 400,
            delta: 0.2,
          ),
        ),
      );

      expect(i.body, contains('about the same as the 4 weeks before'));
    });

    test('a finished trial with nothing to compare says so', () {
      final i = composeTrialInsight(
        progress(
          const TrialResult(
            status: TrialStatus.done,
            nightsDone: 10,
            nightsKept: 10,
          ),
        ),
      );

      expect(i.body, contains('not enough recorded nights to compare'));
    });

    test('an abandoned trial says how many nights were kept', () {
      final i = composeTrialInsight(
        progress(
          const TrialResult(
            status: TrialStatus.abandoned,
            nightsDone: 10,
            nightsKept: 4,
          ),
        ),
      );

      expect(i.priority, 70);
      expect(i.body, contains('Only 4 of 10 nights'));
      expect(i.body, contains('without alcohol'));
    });

    test('every trial sentence passes both language guards', () {
      final texts = <String>[];
      for (final exposure in DayExposure.values.where((e) => e.canAvoid)) {
        for (final outcome in PatternOutcome.values) {
          for (final result in const [
            TrialResult(
              status: TrialStatus.running,
              nightsDone: 3,
              nightsKept: 3,
            ),
            TrialResult(
              status: TrialStatus.done,
              nightsDone: 10,
              nightsKept: 10,
              medianDuring: 50,
              medianBefore: 40,
              delta: 10,
            ),
            TrialResult(
              status: TrialStatus.done,
              nightsDone: 10,
              nightsKept: 10,
              medianDuring: 30,
              medianBefore: 40,
              delta: -10,
            ),
            TrialResult(
              status: TrialStatus.abandoned,
              nightsDone: 10,
              nightsKept: 2,
            ),
          ]) {
            texts.addAll(
              composeTrialInsight(
                progress(
                  result,
                  trial: _trial(avoid: exposure, outcome: outcome),
                ),
              ).texts,
            );
          }
        }
      }

      expect(SleepClaimGuard.firstViolation(texts), isNull);
      expect(CausalLanguageGuard.firstViolation(texts), isNull);
    });

    test('the trial is among the insights, in its place', () {
      final all = composeInsights(
        night: const NightFeatures(dateIso: '2026-12-08', totalSleepMin: 420),
        deviations: const [],
        strain: const StrainAssessment(
          level: StrainLevel.steady,
          systems: {},
          strainNightsInWindow: 0,
          drivers: [],
          possibleContributors: {},
        ),
        hrv: const HrvTrend(status: HrvTrendStatus.insufficient, series: []),
        rhythm: const SleepRhythm(),
        debt: const SleepDebtResult(
          debtHours: 0,
          debtHoursWeekAgo: 0,
          series: [],
          missingNights: 0,
        ),
        patterns: const [],
        dayBefore: const {},
        needHours: 8,
        use24h: true,
        trial: progress(running),
      );

      expect(all.where((i) => i.kind == InsightKind.trial), hasLength(1));
    });
  });
}
