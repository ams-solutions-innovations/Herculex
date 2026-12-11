import 'package:herculex/features/sleep/domain/intelligence/day_exposure.dart';
import 'package:herculex/features/sleep/domain/intelligence/hrv_trend.dart';
import 'package:herculex/features/sleep/domain/intelligence/metric_deviation.dart';
import 'package:herculex/features/sleep/domain/intelligence/night_features.dart';
import 'package:herculex/features/sleep/domain/intelligence/personal_patterns.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_debt.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_insight.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_rhythm.dart';
import 'package:herculex/features/sleep/domain/intelligence/strain_assessment.dart';
import 'package:herculex/features/sleep/domain/intelligence/tonight_outlook.dart';

/// Everything the engine knows about one night, for the sleep page.
class SleepIntelligenceReport {
  const SleepIntelligenceReport({
    required this.night,
    required this.deviations,
    required this.strain,
    required this.hrv,
    required this.rhythm,
    required this.debt,
    required this.patterns,
    required this.dayBefore,
    required this.insights,
    this.outlook,
  });

  final NightFeatures? night;
  final List<MetricDeviation> deviations;
  final StrainAssessment strain;
  final HrvTrend hrv;
  final SleepRhythm rhythm;
  final SleepDebtResult debt;
  final List<PersonalPattern> patterns;
  final Set<DayExposure> dayBefore;
  final List<SleepInsight> insights;

  /// Only for today's night, from mid-afternoon on.
  final TonightOutlook? outlook;
}
