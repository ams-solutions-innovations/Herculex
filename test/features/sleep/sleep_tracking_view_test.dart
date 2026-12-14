// test/features/sleep/sleep_tracking_view_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/features/health/domain/night_biometrics.dart';
import 'package:herculex/features/sleep/application/sleep_intelligence_providers.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/sleep/domain/intelligence/intelligence_params.dart';
import 'package:herculex/features/sleep/domain/intelligence/metric_deviation.dart';
import 'package:herculex/features/sleep/domain/sleep_lifting_correlation.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';
import 'package:herculex/features/sleep/domain/sleep_score_engine.dart';
import 'package:herculex/features/sleep/domain/sleep_weightlifting_impact.dart';
import 'package:herculex/features/sleep/presentation/views/sleep_tracking_view.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_hero_gauge.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_stages_breakdown_card.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_weightlifting_impact_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('Sleep Presentation Widgets Tests', () {
    testWidgets('SleepHeroGauge renders score and duration metrics', (
      tester,
    ) async {
      final record = SleepRecord.fromHours(
        dateIso: '2026-10-13',
        totalHours: 8.0,
        deepHours: 1.8,
        remHours: 1.8,
        lightHours: 4.4,
        restingHr: 54.0,
      );
      final score = SleepScoreEngine.calculate(record);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SleepHeroGauge(
              record: record,
              score: score,
              targetHours: 8.0,
            ),
          ),
        ),
      );

      // Verify header and metrics
      expect(find.text('SLEEP SCORE'), findsOneWidget);
      expect(find.text('HERCULEX ESTIMATE'), findsOneWidget);
      expect(find.text('8h'), findsOneWidget);
      expect(find.text('54 bpm'), findsOneWidget);
    });

    testWidgets('SleepStagesBreakdownCard renders stages correctly', (
      tester,
    ) async {
      final record = SleepRecord.fromHours(
        dateIso: '2026-10-13',
        totalHours: 7.5,
        deepHours: 1.5,
        remHours: 1.5,
        lightHours: 4.0,
        awakeHours: 0.5,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SleepStagesBreakdownCard(record: record),
            ),
          ),
        ),
      );

      expect(find.text('SLEEP STAGES & CYCLES'), findsOneWidget);
      expect(find.text('DEEP SLEEP'), findsOneWidget);
      expect(find.text('REM SLEEP'), findsOneWidget);
      expect(find.text('LIGHT SLEEP'), findsOneWidget);
      expect(find.text('AWAKE TIME'), findsOneWidget);
      expect(find.text('Physical recovery'), findsOneWidget);
      expect(find.text('Mental recovery'), findsOneWidget);
      expect(find.textContaining('estimated by your device'), findsOneWidget);
    });

    testWidgets(
      'SleepWeightliftingImpactCard renders athletic advice and volume factor',
      (tester) async {
        final impact = SleepWeightliftingEngine.evaluate(sleepHours: 5.0);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: SleepWeightliftingImpactCard(impact: impact),
              ),
            ),
          ),
        );

        expect(find.text(impact.statusBadge), findsOneWidget);
        expect(find.text('VOLUME MOD'), findsOneWidget);
        expect(find.text('75%'), findsOneWidget); // 75% volume for <5.5h
        expect(find.text('WHAT IT MEANS FOR TRAINING'), findsOneWidget);
        expect(find.text('SUGGESTIONS FOR TODAY'), findsOneWidget);
      },
    );

    testWidgets('SleepHeroGauge lists the three biggest parts of the score', (
      tester,
    ) async {
      final record = SleepRecord(
        dateIso: '2026-10-13',
        totalHours: 8.0,
        bedtime: DateTime(2026, 10, 12, 23),
        wakeTime: DateTime(2026, 10, 13, 7),
      );
      final score = SleepScoreEngine.calculate(
        record,
        context: const SleepScoreContext(
          needHours: 8.0,
          usualBedtimeMinute: 23 * 60,
          deviations: [
            MetricDeviation(
              metric: SleepMetric.awake,
              status: DeviationStatus.high,
              z: 3.0,
            ),
            MetricDeviation(
              metric: SleepMetric.hrv,
              status: DeviationStatus.normal,
              z: 0.0,
            ),
          ],
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SleepHeroGauge(record: record, score: score),
            ),
          ),
        ),
      );

      // Duration (50 with the stage points), bedtime 15 and vitals 15 lead;
      // the awake part earned nothing, so it is not among the top three.
      expect(find.text('Duration 55/55'), findsOneWidget);
      expect(find.text('Bedtime 15/15'), findsOneWidget);
      expect(find.text('Heart rate and HRV 15/15'), findsOneWidget);
      expect(find.textContaining('Time awake'), findsNothing);
    });

    testWidgets('SleepHeroGauge shows no parts for the population formula', (
      tester,
    ) async {
      final record = SleepRecord.fromHours(
        dateIso: '2026-10-13',
        totalHours: 8,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SleepHeroGauge(
              record: record,
              score: SleepScoreEngine.calculate(record),
            ),
          ),
        ),
      );

      expect(find.textContaining('/'), findsNothing);
    });

    testWidgets("SleepTrackingView hands the night's heart rate to the gauge", (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final record = SleepRecord.fromHours(
        dateIso: '2026-10-13',
        totalHours: 8,
        restingHr: 61,
      );
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          selectedSleepRecordProvider.overrideWith(
            (ref) => Stream.value(record),
          ),
          selectedNightBiometricsProvider.overrideWith(
            (ref) => Stream.value(
              const NightBiometrics(dateIso: '2026-10-13', lowestHrBpm: 48),
            ),
          ),
          todaySleepProvider.overrideWith((ref) => Stream.value(null)),
          sleepHistoryProvider(30).overrideWith((ref) => Stream.value([])),
          sleepHistoryProvider(
            wakePatternDays,
          ).overrideWith((ref) => Stream.value([])),
          sleepLiftingCorrelationProvider.overrideWith(
            (ref) => Future.value(SleepLiftingCorrelation.empty()),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: SleepTrackingView()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('LOWEST HR'), findsOneWidget);
      expect(find.text('48 bpm'), findsOneWidget);
    });

    testWidgets('SleepTrackingView shows no lifting card without a night', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          selectedSleepRecordProvider.overrideWith((ref) => Stream.value(null)),
          todaySleepProvider.overrideWith((ref) => Stream.value(null)),
          sleepHistoryProvider(30).overrideWith((ref) => Stream.value([])),
          sleepHistoryProvider(
            wakePatternDays,
          ).overrideWith((ref) => Stream.value([])),
          sleepLiftingCorrelationProvider.overrideWith(
            (ref) => Future.value(SleepLiftingCorrelation.empty()),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: SleepTrackingView()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byType(SleepWeightliftingImpactCard), findsNothing);
      expect(find.text('FULL CAPACITY'), findsNothing);
    });

    testWidgets('SleepTrackingView shows the lifting card for a night', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final record = SleepRecord.fromHours(
        dateIso: '2026-10-13',
        totalHours: 5,
      );
      tester.view.physicalSize = const Size(900, 6000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          selectedSleepRecordProvider.overrideWith(
            (ref) => Stream.value(record),
          ),
          todaySleepProvider.overrideWith((ref) => Stream.value(record)),
          sleepScoreProvider(record).overrideWithValue(null),
          sleepHistoryProvider(30).overrideWith((ref) => Stream.value([])),
          sleepHistoryProvider(
            wakePatternDays,
          ).overrideWith((ref) => Stream.value([])),
          sleepLiftingCorrelationProvider.overrideWith(
            (ref) => Future.value(SleepLiftingCorrelation.empty()),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: SleepTrackingView()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byType(SleepWeightliftingImpactCard), findsOneWidget);
    });

    testWidgets('the lifting card agrees with a good score', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final record = SleepRecord.fromHours(
        dateIso: '2026-10-13',
        totalHours: 6.5,
      );
      tester.view.physicalSize = const Size(900, 6000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          selectedSleepRecordProvider.overrideWith(
            (ref) => Stream.value(record),
          ),
          todaySleepProvider.overrideWith((ref) => Stream.value(record)),
          sleepScoreProvider(record).overrideWithValue(
            const SleepRecoveryScore(
              score: 81,
              category: SleepRecoveryCategory.prime,
              title: 'Good night',
              description: 'A solid night. Train as planned.',
            ),
          ),
          sleepHistoryProvider(30).overrideWith((ref) => Stream.value([])),
          sleepHistoryProvider(
            wakePatternDays,
          ).overrideWith((ref) => Stream.value([])),
          sleepLiftingCorrelationProvider.overrideWith(
            (ref) => Future.value(SleepLiftingCorrelation.empty()),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: SleepTrackingView()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(
        find.text('Good sleep, but short: one set less per exercise'),
        findsOneWidget,
      );
    });

    testWidgets(
      'SleepTrackingView responds to swipe gestures to change selected date',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final container = ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            selectedSleepRecordProvider.overrideWith(
              (ref) => Stream.value(null),
            ),
            todaySleepProvider.overrideWith((ref) => Stream.value(null)),
            sleepHistoryProvider(30).overrideWith((ref) => Stream.value([])),
            sleepHistoryProvider(
              wakePatternDays,
            ).overrideWith((ref) => Stream.value([])),
            sleepLiftingCorrelationProvider.overrideWith(
              (ref) => Future.value(SleepLiftingCorrelation.empty()),
            ),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: SleepTrackingView()),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        final initialDate = container.read(selectedSleepDateProvider);

        // Swipe right to navigate to previous day
        await tester.drag(find.byType(SleepTrackingView), const Offset(300, 0));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        final previousDate = container.read(selectedSleepDateProvider);
        expect(
          previousDate.day,
          initialDate.subtract(const Duration(days: 1)).day,
        );

        // Swipe left to navigate forward to today
        await tester.drag(
          find.byType(SleepTrackingView),
          const Offset(-300, 0),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        final nextDate = container.read(selectedSleepDateProvider);
        expect(nextDate.day, initialDate.day);
      },
    );
  });
}
