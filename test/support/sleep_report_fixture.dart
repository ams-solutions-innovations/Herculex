import 'package:herculex/features/sleep/domain/intelligence/day_exposure.dart';
import 'package:herculex/features/sleep/domain/intelligence/hrv_trend.dart';
import 'package:herculex/features/sleep/domain/intelligence/metric_deviation.dart';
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
}) => SleepIntelligenceReport(
  night: null,
  deviations: deviations,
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
  patterns: patterns,
  dayBefore: dayBefore,
  insights: insights,
  outlook: outlook,
);
