import 'package:herculex/features/sleep/domain/intelligence/day_exposure.dart';
import 'package:herculex/features/sleep/domain/intelligence/hrv_trend.dart';
import 'package:herculex/features/sleep/domain/intelligence/metric_deviation.dart';
import 'package:herculex/features/sleep/domain/intelligence/night_features.dart';
import 'package:herculex/features/sleep/domain/intelligence/personal_patterns.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_debt.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_insight.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_intelligence_report.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_rhythm.dart';
import 'package:herculex/features/sleep/domain/intelligence/strain_assessment.dart';
import 'package:herculex/features/sleep/domain/intelligence/tonight_outlook.dart';

/// A report with nothing in it but what the test asks for.
SleepIntelligenceReport buildSleepReport({
  List<SleepInsight> insights = const [],
  TonightOutlook? outlook,
  List<PersonalPattern> patterns = const [],
  List<MetricDeviation> deviations = const [],
  Set<DayExposure> dayBefore = const {},
  NightFeatures? night,
  StrainAssessment strain = const StrainAssessment(
    level: StrainLevel.steady,
    systems: {},
    strainNightsInWindow: 0,
    drivers: [],
    possibleContributors: {},
  ),
  HrvTrend hrv = const HrvTrend(
    status: HrvTrendStatus.insufficient,
    series: [],
  ),
  SleepRhythm rhythm = const SleepRhythm(),
  double debtHours = 0,
}) => SleepIntelligenceReport(
  night: night,
  deviations: deviations,
  strain: strain,
  hrv: hrv,
  rhythm: rhythm,
  debt: SleepDebtResult(
    debtHours: debtHours,
    debtHoursWeekAgo: 0,
    series: const [],
    missingNights: 0,
  ),
  patterns: patterns,
  dayBefore: dayBefore,
  insights: insights,
  outlook: outlook,
);
