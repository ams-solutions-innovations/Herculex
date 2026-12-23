import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/features/dashboard/application/dashboard_providers.dart';
import 'package:herculex/features/health/domain/night_biometrics.dart';
import 'package:herculex/features/health/domain/sleep_night_detail.dart';
import 'package:herculex/features/settings/application/clock_format_provider.dart';
import 'package:herculex/features/sleep/application/night_vitals_access_provider.dart';
import 'package:herculex/features/sleep/application/sleep_apply_to_workout.dart';
import 'package:herculex/features/sleep/application/sleep_intelligence_providers.dart';
import 'package:herculex/features/sleep/application/sleep_page_providers.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/sleep/application/wake_alarm_providers.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_intelligence_report.dart';
import 'package:herculex/features/sleep/domain/sleep_day.dart';
import 'package:herculex/features/sleep/domain/sleep_lifting_correlation.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';
import 'package:herculex/features/sleep/presentation/views/sleep_tracking_view.dart';
import 'package:herculex/services/platform/alarm_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_clock.dart';
import 'fixed_sleep_day.dart';

/// The morning the Sleep page tests look at.
final sleepPageDay = DateTime(2026, 12, 9);
const sleepPageIso = '2026-12-09';

/// Pumps the Sleep page on a tall screen with the given night and nothing
/// else behind it, and returns the container it reads from.
Future<ProviderContainer> pumpSleepPage(
  WidgetTester tester, {
  required SharedPreferences prefs,
  Widget home = const SleepTrackingView(),
  SleepRecord? record,
  List<SleepRecord> history = const [],
  List<SleepSegment> segments = const [],
  NightBiometrics? biometrics,
  SleepIntelligenceReport? report,
  List<Override> overrides = const [],
  ThemeData? theme,
  Size size = const Size(900, 9000),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      clockProvider.overrideWithValue(FakeClock(DateTime(2026, 12, 9, 9))),
      use24HourClockProvider.overrideWithValue(true),
      selectedSleepRecordProvider.overrideWith((ref) => Stream.value(record)),
      todaySleepProvider.overrideWith((ref) => Stream.value(record)),
      selectedNightBiometricsProvider.overrideWith(
        (ref) => Stream.value(biometrics),
      ),
      sleepSegmentsForNightProvider(
        sleepPageIso,
      ).overrideWith((ref) => Stream.value(segments)),
      sleepHistoryProvider(
        sleepTrendHistoryDays,
      ).overrideWith((ref) => Stream.value(history)),
      sleepHistoryProvider(
        wakePatternDays,
      ).overrideWith((ref) => Stream.value(history)),
      nightFeaturesProvider.overrideWith((ref) => Stream.value(const [])),
      sleepLiftingCorrelationProvider.overrideWith(
        (ref) => Future.value(SleepLiftingCorrelation.empty()),
      ),
      nightVitalsAccessProvider.overrideWith((ref) async => true),
      // The morning of [sleepPageDay]; the real one keeps a timer running.
      fixedSleepDay(SleepDay(date: sleepPageDay, phase: SleepDayPhase.morning)),
      // Nothing planned; the real one keeps a timer running until midnight.
      todaysScheduledWorkoutProvider.overrideWith((ref) async => null),
      sleepDayWorkoutProvider.overrideWith((ref) async => null),
      // A build that cannot set an alarm, so the page has no alarm card and
      // no stream of tomorrow's sessions behind it. The alarm card's own tests
      // override both.
      alarmServiceProvider.overrideWithValue(const NoAlarmService()),
      firstSessionTomorrowProvider.overrideWith((ref) async => null),
      calendarEventsSourceProvider.overrideWithValue(null),
      if (report != null)
        sleepIntelligenceProvider(
          sleepPageIso,
        ).overrideWith((ref) async => report),
      ...overrides,
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: theme,
        themeAnimationDuration: Duration.zero,
        builder: (c, w) => MediaQuery(
          data: MediaQuery.of(
            c,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: w!,
        ),
        home: home,
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  return container;
}
