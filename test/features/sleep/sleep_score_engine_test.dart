import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/sleep/domain/intelligence/intelligence_params.dart';
import 'package:herculex/features/sleep/domain/intelligence/metric_deviation.dart';
import 'package:herculex/features/sleep/domain/intelligence/robust_stats.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';
import 'package:herculex/features/sleep/domain/sleep_score_engine.dart';

MetricDeviation _z(SleepMetric metric, double z) =>
    MetricDeviation(metric: metric, status: DeviationStatus.normal, z: z);

SleepRecord _night({
  double hours = 8.0,
  DateTime? bedtime,
  bool isManual = false,
  SleepStageBreakdown? stages,
}) => SleepRecord(
  dateIso: '2026-12-10',
  totalHours: hours,
  bedtime: bedtime ?? DateTime(2026, 12, 9, 23),
  wakeTime: DateTime(2026, 12, 10, 7),
  isManual: isManual,
  stages: stages,
);

const _bed2300 = 23 * 60;

SleepScoreContext _usual({
  double need = 8.0,
  List<MetricDeviation>? deviations,
  int? usualBedtimeMinute = _bed2300,
  RobustBaseline? deep,
  RobustBaseline? rem,
}) => SleepScoreContext(
  needHours: need,
  deviations:
      deviations ??
      [
        _z(SleepMetric.awake, 0),
        _z(SleepMetric.sleepingHr, 0),
        _z(SleepMetric.hrv, 0),
      ],
  usualBedtimeMinute: usualBedtimeMinute,
  deepBaseline: deep,
  remBaseline: rem,
);

ScoreContribution _part(SleepRecoveryScore s, String label) =>
    s.contributions.firstWhere((c) => c.label == label);

void main() {
  group('personal score', () {
    test('a night at need with usual vitals scores at least 90', () {
      final score = SleepScoreEngine.calculate(_night(), context: _usual());
      expect(score.score, greaterThanOrEqualTo(90));
      expect(score.category, SleepRecoveryCategory.optimal);
      expect(score.title, 'Great night');
    });

    test('missing vitals move their points to duration', () {
      final score = SleepScoreEngine.calculate(
        _night(hours: 4, bedtime: DateTime(2026, 12, 10, 3)),
        context: _usual(deviations: const [], usualBedtimeMinute: null),
      );
      // Nothing but duration is known, so 4 of 8 hours is half the points.
      expect(score.score, 50);
      expect(score.contributions, hasLength(1));
      expect(_part(score, 'Duration').max, 100);
    });

    test('contributions add up to the score', () {
      final score = SleepScoreEngine.calculate(
        _night(hours: 7.0),
        context: _usual(
          deviations: [
            _z(SleepMetric.awake, 1.0),
            _z(SleepMetric.sleepingHr, 0.5),
            _z(SleepMetric.hrv, -0.5),
          ],
        ),
      );
      final sum = score.contributions.fold(0.0, (s, c) => s + c.points);
      expect(score.score, sum.round());
      final maxSum = score.contributions.fold(0.0, (s, c) => s + c.max);
      expect(maxSum, 100);
    });

    test('contributions are listed largest first', () {
      final score = SleepScoreEngine.calculate(
        _night(hours: 6.0),
        context: _usual(),
      );
      final points = [for (final c in score.contributions) c.points];
      expect(points, [...points]..sort((a, b) => b.compareTo(a)));
      expect(score.contributions.first.label, 'Duration');
    });

    test('time awake two spreads above usual gives no awake points', () {
      final score = SleepScoreEngine.calculate(
        _night(),
        context: _usual(
          deviations: [
            _z(SleepMetric.awake, SleepIntelligenceParams.scoreZeroZ),
          ],
        ),
      );
      expect(_part(score, 'Time awake').points, 0);
    });

    test('less awake time than usual is not punished', () {
      final score = SleepScoreEngine.calculate(
        _night(),
        context: _usual(deviations: [_z(SleepMetric.awake, -2.0)]),
      );
      expect(
        _part(score, 'Time awake').points,
        SleepIntelligenceParams.scoreAwakePoints,
      );
    });

    group('bedtime', () {
      test('within 30 minutes of usual keeps every point', () {
        final score = SleepScoreEngine.calculate(
          _night(bedtime: DateTime(2026, 12, 9, 23, 25)),
          context: _usual(),
        );
        expect(
          _part(score, 'Bedtime').points,
          SleepIntelligenceParams.scoreBedtimePoints,
        );
      });

      test('two hours off usual gives none', () {
        final score = SleepScoreEngine.calculate(
          _night(bedtime: DateTime(2026, 12, 10, 1)),
          context: _usual(),
        );
        expect(_part(score, 'Bedtime').points, 0);
      });

      test('an hour and a quarter off usual gives half', () {
        final score = SleepScoreEngine.calculate(
          _night(bedtime: DateTime(2026, 12, 10, 0, 15)),
          context: _usual(),
        );
        expect(_part(score, 'Bedtime').points, closeTo(7.5, 1e-9));
      });

      test('is judged across midnight', () {
        final score = SleepScoreEngine.calculate(
          _night(bedtime: DateTime(2026, 12, 10, 0, 10)),
          context: _usual(usualBedtimeMinute: 23 * 60 + 50),
        );
        expect(
          _part(score, 'Bedtime').points,
          SleepIntelligenceParams.scoreBedtimePoints,
        );
      });

      test('a hand-entered night is not judged on bedtime', () {
        final score = SleepScoreEngine.calculate(
          _night(isManual: true),
          context: _usual(),
        );
        expect(score.contributions.where((c) => c.label == 'Bedtime'), isEmpty);
      });
    });

    group('heart rate and HRV', () {
      test('a higher sleeping heart rate costs points', () {
        final score = SleepScoreEngine.calculate(
          _night(),
          context: _usual(deviations: [_z(SleepMetric.sleepingHr, 2.0)]),
        );
        expect(_part(score, 'Heart rate and HRV').points, 0);
      });

      test('a lower HRV costs points, a higher one does not', () {
        final low = SleepScoreEngine.calculate(
          _night(),
          context: _usual(deviations: [_z(SleepMetric.hrv, -2.0)]),
        );
        final high = SleepScoreEngine.calculate(
          _night(),
          context: _usual(deviations: [_z(SleepMetric.hrv, 2.0)]),
        );
        expect(_part(low, 'Heart rate and HRV').points, 0);
        expect(
          _part(high, 'Heart rate and HRV').points,
          SleepIntelligenceParams.scoreVitalsPoints,
        );
      });

      test('the two signals share the points', () {
        final score = SleepScoreEngine.calculate(
          _night(),
          context: _usual(
            deviations: [
              _z(SleepMetric.sleepingHr, 2.0),
              _z(SleepMetric.hrv, 2.0),
            ],
          ),
        );
        expect(_part(score, 'Heart rate and HRV').points, closeTo(7.5, 1e-9));
      });
    });

    group('stages', () {
      const usual = RobustBaseline(median: 90, mad: 10, n: 20);
      final stages = SleepStageBreakdown.fromHours(
        deepHours: 0.5,
        remHours: 2.0,
        lightHours: 4.5,
        awakeHours: 0.4,
      );

      test('less deep sleep than usual costs points', () {
        final score = SleepScoreEngine.calculate(
          _night(stages: stages),
          context: _usual(deep: usual),
        );
        expect(_part(score, 'Stages (estimate)').points, 0);
      });

      test('more REM than usual is not punished', () {
        final score = SleepScoreEngine.calculate(
          _night(stages: stages),
          context: _usual(rem: usual),
        );
        expect(
          _part(score, 'Stages (estimate)').points,
          SleepIntelligenceParams.scoreStagePoints,
        );
      });

      test('without stages or baselines the points go to duration', () {
        final noStages = SleepScoreEngine.calculate(
          _night(),
          context: _usual(deep: usual),
        );
        final noBaseline = SleepScoreEngine.calculate(
          _night(stages: stages),
          context: _usual(),
        );
        for (final s in [noStages, noBaseline]) {
          expect(
            s.contributions.where((c) => c.label == 'Stages (estimate)'),
            isEmpty,
          );
        }
      });
    });

    test('no sleep recorded scores zero with plain wording', () {
      final score = SleepScoreEngine.calculate(
        _night(hours: 0),
        context: _usual(),
      );
      expect(score.score, 0);
      expect(score.title, 'Rough night');
      expect(score.description, 'No sleep was recorded for this night.');
    });

    test('the score never exceeds the share of the need slept', () {
      for (final hours in [1.0, 3.0, 5.0, 6.24]) {
        final score = SleepScoreEngine.calculate(
          _night(hours: hours),
          context: _usual(),
        );
        expect(score.score, lessThanOrEqualTo((hours / 8 * 100).round()));
      }
    });

    test(
      'a 5 h night against 8 h is not called good, whatever else was usual',
      () {
        final score = SleepScoreEngine.calculate(
          _night(hours: 5.0),
          context: _usual(),
        );
        expect(score.score, lessThanOrEqualTo(63));
        expect(score.category.index, greaterThanOrEqualTo(2));
        expect(score.title, isNot('Good night'));
        expect(score.title, isNot('Great night'));
      },
    );

    test('a very short night reads as short on recovery or worse', () {
      final score = SleepScoreEngine.calculate(
        _night(hours: 3.0),
        context: _usual(),
      );
      expect(score.score, lessThanOrEqualTo(38));
      expect(
        score.category,
        anyOf(SleepRecoveryCategory.deficit, SleepRecoveryCategory.critical),
      );
    });

    test('a night at 78% of need cannot be a great night', () {
      final score = SleepScoreEngine.calculate(
        _night(hours: 6.24),
        context: _usual(),
      );
      expect(score.score, lessThanOrEqualTo(78));
      expect(score.title, isNot('Great night'));
    });

    test('descriptions claim nothing the night did not measure', () {
      for (final hours in [3.0, 5.0, 6.5, 8.0]) {
        final d = SleepScoreEngine.calculate(
          _night(hours: hours),
          context: _usual(),
        ).description;
        expect(d, isNot(contains('rhythm')));
        expect(d, isNot(contains('looked usual')));
      }
    });

    test('a night close to need keeps its tier', () {
      final score = SleepScoreEngine.calculate(
        _night(hours: 6.5),
        context: _usual(),
      );
      expect(score.category.index, lessThanOrEqualTo(1));
    });

    test('a long night with poor vitals can still fall to a low tier', () {
      final score = SleepScoreEngine.calculate(
        _night(),
        context: _usual(
          deviations: [
            _z(SleepMetric.awake, 3.0),
            _z(SleepMetric.sleepingHr, 3.0),
            _z(SleepMetric.hrv, -3.0),
          ],
          usualBedtimeMinute: 18 * 60,
        ),
      );
      expect(score.score, lessThan(60));
    });
  });

  group('without a context', () {
    test('the population formula runs and shows no parts', () {
      final record = SleepRecord.fromHours(
        dateIso: '2026-10-14',
        totalHours: 8.0,
        deepHours: 1.6,
        remHours: 1.76,
        lightHours: 4.64,
        awakeHours: 0.3,
      );
      final score = SleepScoreEngine.calculate(record);
      expect(score.score, greaterThanOrEqualTo(90));
      expect(score.contributions, isEmpty);
    });
  });
}
