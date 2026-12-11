import 'package:herculex/features/sleep/domain/intelligence/day_exposure.dart';
import 'package:herculex/features/sleep/domain/intelligence/intelligence_params.dart';
import 'package:herculex/features/sleep/domain/intelligence/metric_deviation.dart';

enum StrainLevel { steady, single, strain, persistent }

enum StrainSystem { cardiac, respiratory, thermal }

/// Whether the body worked harder overnight, and what the day before might
/// have added. A possibility, never a diagnosis.
class StrainAssessment {
  const StrainAssessment({
    required this.level,
    required this.systems,
    required this.strainNightsInWindow,
    required this.drivers,
    required this.possibleContributors,
  });

  final StrainLevel level;

  /// The systems that moved away from the user's usual tonight.
  final Set<StrainSystem> systems;

  /// Strain nights among tonight and the nights before it, within the
  /// persistence window.
  final int strainNightsInWindow;

  /// The metrics that moved: higher heart rate, lower HRV, faster breathing,
  /// lower oxygen, warmer skin.
  final List<MetricDeviation> drivers;
  final Set<DayExposure> possibleContributors;
}

/// What the day before can add to a night like this (spec §5).
const _contributors = {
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

/// The system a metric belongs to when it moved the way strain does, else
/// null. Calibrating and missing metrics never reach this.
StrainSystem? _systemOf(MetricDeviation d) {
  switch (d.metric) {
    case SleepMetric.sleepingHr:
      return d.status == DeviationStatus.high ? StrainSystem.cardiac : null;
    case SleepMetric.hrv:
      return d.status == DeviationStatus.low ? StrainSystem.cardiac : null;
    case SleepMetric.respRate:
      return d.status == DeviationStatus.high ? StrainSystem.respiratory : null;
    case SleepMetric.spo2:
      return d.status == DeviationStatus.low ? StrainSystem.respiratory : null;
    case SleepMetric.temperature:
      return d.status == DeviationStatus.high ? StrainSystem.thermal : null;
    case SleepMetric.totalSleep:
    case SleepMetric.awake:
    case SleepMetric.lowestHr:
      return null;
  }
}

List<MetricDeviation> _driversOf(List<MetricDeviation> night) => [
  for (final d in night)
    if (_systemOf(d) != null) d,
];

Set<StrainSystem> _systemsOf(List<MetricDeviation> night) => {
  for (final d in night)
    if (_systemOf(d) != null) _systemOf(d)!,
};

bool _isStrain(List<MetricDeviation> night) =>
    _systemsOf(night).length >= SleepIntelligenceParams.strainMinSystems;

/// One metric off, or several in one system, is *single*; two or more systems
/// is *strain*; strain tonight and on another night of the last three is
/// *persistent*. [previousNights] are the nights before tonight, newest first.
StrainAssessment assessStrain({
  required List<MetricDeviation> tonight,
  required List<List<MetricDeviation>> previousNights,
  required Set<DayExposure> dayBefore,
}) {
  final drivers = _driversOf(tonight);
  final systems = _systemsOf(tonight);
  final tonightIsStrain = _isStrain(tonight);

  final earlier = previousNights
      .take(SleepIntelligenceParams.persistenceWindow - 1)
      .where(_isStrain)
      .length;
  final strainNights = (tonightIsStrain ? 1 : 0) + earlier;

  final StrainLevel level;
  if (drivers.isEmpty) {
    level = StrainLevel.steady;
  } else if (!tonightIsStrain) {
    level = StrainLevel.single;
  } else if (strainNights >= SleepIntelligenceParams.persistenceMinNights) {
    level = StrainLevel.persistent;
  } else {
    level = StrainLevel.strain;
  }

  return StrainAssessment(
    level: level,
    systems: systems,
    strainNightsInWindow: strainNights,
    drivers: drivers,
    possibleContributors: level == StrainLevel.steady
        ? const {}
        : dayBefore.intersection(_contributors),
  );
}
