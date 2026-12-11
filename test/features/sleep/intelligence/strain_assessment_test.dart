import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/sleep/domain/intelligence/day_exposure.dart';
import 'package:herculex/features/sleep/domain/intelligence/intelligence_params.dart';
import 'package:herculex/features/sleep/domain/intelligence/metric_deviation.dart';
import 'package:herculex/features/sleep/domain/intelligence/strain_assessment.dart';

/// One night's deviations: everything normal except [off].
List<MetricDeviation> _night([
  Map<SleepMetric, DeviationStatus> off = const {},
]) => [
  for (final m in SleepMetric.values)
    MetricDeviation(
      metric: m,
      status: off[m] ?? DeviationStatus.normal,
      z: switch (off[m]) {
        DeviationStatus.high => 2.5,
        DeviationStatus.low => -2.5,
        _ => 0.0,
      },
    ),
];

const _hrHigh = {SleepMetric.sleepingHr: DeviationStatus.high};
const _tempHigh = {SleepMetric.temperature: DeviationStatus.high};

Map<SleepMetric, DeviationStatus> _both() => {..._hrHigh, ..._tempHigh};

StrainAssessment _assess(
  List<MetricDeviation> tonight, {
  List<List<MetricDeviation>> previous = const [],
  Set<DayExposure> dayBefore = const {},
}) => assessStrain(
  tonight: tonight,
  previousNights: previous,
  dayBefore: dayBefore,
);

void main() {
  test('nothing off is steady', () {
    final a = _assess(_night());
    expect(a.level, StrainLevel.steady);
    expect(a.systems, isEmpty);
    expect(a.drivers, isEmpty);
    expect(a.possibleContributors, isEmpty);
  });

  test('one high metric is single', () {
    final a = _assess(_night(_hrHigh));
    expect(a.level, StrainLevel.single);
    expect(a.systems, {StrainSystem.cardiac});
    expect(a.drivers.map((d) => d.metric), [SleepMetric.sleepingHr]);
  });

  test('two metrics in one system are still single', () {
    final a = _assess(
      _night({
        SleepMetric.sleepingHr: DeviationStatus.high,
        SleepMetric.hrv: DeviationStatus.low,
      }),
    );
    expect(a.level, StrainLevel.single);
    expect(a.systems, {StrainSystem.cardiac});
    expect(a.drivers, hasLength(2));
  });

  test('higher heart rate and higher temperature is strain', () {
    final a = _assess(_night(_both()));
    expect(a.level, StrainLevel.strain);
    expect(a.systems, {StrainSystem.cardiac, StrainSystem.thermal});
    expect(a.strainNightsInWindow, 1);
  });

  test('only the direction that means strain counts', () {
    final a = _assess(
      _night({
        SleepMetric.sleepingHr: DeviationStatus.low,
        SleepMetric.hrv: DeviationStatus.high,
        SleepMetric.respRate: DeviationStatus.low,
        SleepMetric.spo2: DeviationStatus.high,
        SleepMetric.temperature: DeviationStatus.low,
      }),
    );
    expect(a.level, StrainLevel.steady);
  });

  test('low HRV is cardiac, fast breathing and low oxygen are respiratory', () {
    expect(_assess(_night({SleepMetric.hrv: DeviationStatus.low})).systems, {
      StrainSystem.cardiac,
    });
    expect(
      _assess(_night({SleepMetric.respRate: DeviationStatus.high})).systems,
      {StrainSystem.respiratory},
    );
    expect(_assess(_night({SleepMetric.spo2: DeviationStatus.low})).systems, {
      StrainSystem.respiratory,
    });
  });

  test('sleep length and awake time never count', () {
    final a = _assess(
      _night({
        SleepMetric.totalSleep: DeviationStatus.low,
        SleepMetric.awake: DeviationStatus.high,
      }),
    );
    expect(a.level, StrainLevel.steady);
  });

  test('two strain nights of three is persistent', () {
    final a = _assess(_night(_both()), previous: [_night(), _night(_both())]);
    expect(a.level, StrainLevel.persistent);
    expect(a.strainNightsInWindow, 2);
  });

  test('strain a night ago and not tonight is not persistent', () {
    final a = _assess(_night(_hrHigh), previous: [_night(_both()), _night()]);
    expect(a.level, StrainLevel.single);
    expect(a.strainNightsInWindow, 1);
  });

  test('strain tonight and once two nights ago is persistent', () {
    final a = _assess(_night(_both()), previous: [_night(), _night(_both())]);
    expect(a.level, StrainLevel.persistent);
  });

  test('only the persistence window is looked at', () {
    final a = _assess(
      _night(_both()),
      previous: [_night(), _night(), _night(_both())],
    );
    expect(a.strainNightsInWindow, 1);
    expect(a.level, StrainLevel.strain);
    expect(SleepIntelligenceParams.persistenceWindow, 3);
  });

  test('calibrating metrics never count', () {
    final a = _assess([
      for (final m in SleepMetric.values)
        MetricDeviation(
          metric: m,
          status: DeviationStatus.calibrating,
          z: null,
          nightsUntilReady: 5,
        ),
    ]);
    expect(a.level, StrainLevel.steady);
  });

  test('missing metrics never count', () {
    final a = _assess([
      for (final m in SleepMetric.values)
        MetricDeviation(metric: m, status: DeviationStatus.missing),
    ]);
    expect(a.level, StrainLevel.steady);
  });

  test('alcohol the evening before is a possible contributor', () {
    final a = _assess(
      _night(_both()),
      dayBefore: {
        DayExposure.alcohol,
        DayExposure.trainingDay,
        DayExposure.restDay,
      },
    );
    expect(a.possibleContributors, {DayExposure.alcohol});
  });

  test('every listed contributor is passed through', () {
    final all = {
      DayExposure.alcohol,
      DayExposure.lateSession,
      DayExposure.hardSession,
      DayExposure.heavyLowerBody,
      DayExposure.highVolume,
      DayExposure.heavyDinner,
      DayExposure.highSodium,
      DayExposure.lateCaffeine,
      DayExposure.lateMeal,
      DayExposure.lutealPhase,
      DayExposure.stress,
      DayExposure.travel,
      DayExposure.unwell,
    };
    final a = _assess(_night(_hrHigh), dayBefore: all);
    expect(a.possibleContributors, all);
    expect(
      _assess(
        _night(_hrHigh),
        dayBefore: {DayExposure.highSteps, DayExposure.fastingOvernight},
      ).possibleContributors,
      isEmpty,
    );
  });
}
