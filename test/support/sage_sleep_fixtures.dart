import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/health/domain/night_biometrics.dart';
import 'package:herculex/features/health/domain/sleep_night_detail.dart';
import 'package:herculex/features/sleep/domain/intelligence/day_exposure.dart';
import 'package:herculex/features/sleep/domain/intelligence/intelligence_params.dart';
import 'package:herculex/features/sleep/domain/intelligence/metric_deviation.dart';
import 'package:herculex/features/sleep/domain/intelligence/personal_patterns.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_insight.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_intelligence_report.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';
import 'package:herculex/features/sleep/presentation/views/sleep_tracking_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'sleep_page_harness.dart';
import 'sleep_report_fixture.dart';

/// A staged night with a full report, for looking at the Sleep page in Sage.
final _bed = DateTime(2026, 12, 8, 23);
final _wake = DateTime(2026, 12, 9, 7);

SleepSegment _segment(SleepStage stage, int fromMin, int toMin) => (
  stage: stage,
  from: _bed.add(Duration(minutes: fromMin)),
  to: _bed.add(Duration(minutes: toMin)),
);

final sageSegments = [
  _segment(SleepStage.light, 0, 60),
  _segment(SleepStage.deep, 60, 150),
  _segment(SleepStage.light, 150, 250),
  _segment(SleepStage.awake, 250, 260),
  _segment(SleepStage.rem, 260, 300),
  _segment(SleepStage.light, 300, 360),
  _segment(SleepStage.rem, 360, 480),
];

final sageRecord = SleepRecord(
  dateIso: sleepPageIso,
  totalHours: 7.8,
  bedtime: _bed,
  wakeTime: _wake,
  stages: const SleepStageBreakdown(
    deepMinutes: 90,
    remMinutes: 160,
    lightMinutes: 220,
    awakeMinutes: 10,
  ),
);

final sageHistory = [
  for (var i = 0; i < 10; i++)
    SleepRecord(
      dateIso: '2026-12-${(9 - i).toString().padLeft(2, '0')}',
      totalHours: 6.5 + (i % 4) * 0.5,
      bedtime: DateTime(2026, 12, 8 - i, 23),
      wakeTime: DateTime(2026, 12, 9 - i, 6 + i % 2),
      restingHr: 55,
    ),
].where((r) => !r.dateIso.endsWith('-00')).toList();

MetricDeviation _hrv() => const MetricDeviation(
  metric: SleepMetric.hrv,
  status: DeviationStatus.normal,
  value: 4.0943445622221,
  z: 0.2,
  nightsUntilReady: 0,
  usualRange: (low: 3.9512437185814, high: 4.158883083359672),
  baseline: null,
);

SleepIntelligenceReport sageReport() => buildSleepReport(
  debtHours: 3,
  deviations: [_hrv()],
  patterns: [
    PersonalPattern(
      exposure: DayExposure.alcohol,
      outcome: PatternOutcome.sleepingHr,
      nWith: 8,
      nWithout: 40,
      medianWith: 58,
      medianWithout: 52,
      delta: 6,
      effectMads: 2.1,
      consistency: 0.75,
      nOnEffectSide: 6,
      pValue: 0.01,
      strength: PatternStrength.consistent,
      firstNightIso: '2026-10-01',
      lastNightIso: '2026-12-09',
      solidStretch: true,
    ),
  ],
  insights: const [
    SleepInsight(
      id: 'i1',
      kind: InsightKind.lastNight,
      certainty: InsightCertainty.measured,
      priority: 90,
      title: 'A steady night',
      body: 'Your night was close to your usual.',
    ),
  ],
);

/// Pumps the Sleep page with that night, in [design] and [brightness].
Future<void> pumpSageSleep(
  WidgetTester t, {
  HxDesign design = HxDesign.sage,
  Brightness brightness = Brightness.light,
  Size size = const Size(390, 9000),
  double textScale = 1,
  bool noNight = false,
  Widget? home,
  List<Override> overrides = const [],
}) async {
  // A second call in one test starts from an empty tree, not the old state.
  await t.pumpWidget(const SizedBox.shrink());
  await t.pump(const Duration(seconds: 1));
  SharedPreferences.setMockInitialValues({});
  final (oldBrightness, oldDesign) = (AppColors.brightness, AppColors.design);
  AppColors.brightness = brightness;
  AppColors.design = design;
  addTearDown(() {
    AppColors.brightness = oldBrightness;
    AppColors.design = oldDesign;
  });
  await pumpSleepPage(
    t,
    prefs: await SharedPreferences.getInstance(),
    home: home ?? const SleepTrackingView(),
    overrides: overrides,
    theme: AppTheme.buildTheme(brightness, AppColorTheme.classicBlue, design),
    size: size,
    textScale: textScale,
    record: noNight ? null : sageRecord,
    segments: noNight ? const [] : sageSegments,
    history: sageHistory,
    report: sageReport(),
    biometrics: noNight
        ? null
        : const NightBiometrics(
            dateIso: sleepPageIso,
            hrvMs: 60,
            lowestHrBpm: 48,
          ),
  );
  await t.pump(const Duration(seconds: 2));
}
