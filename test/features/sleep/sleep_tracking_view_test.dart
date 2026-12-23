// test/features/sleep/sleep_tracking_view_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/health/domain/sleep_night_detail.dart';
import 'package:herculex/features/sleep/application/sleep_intelligence_providers.dart';
import 'package:herculex/features/sleep/application/sleep_page_providers.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/sleep/domain/intelligence/intelligence_params.dart';
import 'package:herculex/features/sleep/domain/intelligence/metric_deviation.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_insight.dart';
import 'package:herculex/features/sleep/domain/night_picture.dart';
import 'package:herculex/features/sleep/domain/sleep_lifting_correlation.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';
import 'package:herculex/features/sleep/domain/sleep_score_engine.dart';
import 'package:herculex/features/sleep/domain/sleep_weightlifting_impact.dart';
import 'package:herculex/features/sleep/presentation/views/sleep_tracking_view.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_debt_card.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_insights_section.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_ring.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_stage_tiles.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_summary_card.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_timeline_card.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_weightlifting_impact_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
import '../../support/fixed_sleep_day.dart';
import '../../support/sleep_page_harness.dart';
import '../../support/sleep_report_fixture.dart';

final _bed = DateTime(2026, 12, 8, 23);
final _wake = DateTime(2026, 12, 9, 7);

SleepSegment _segment(SleepStage stage, int fromMin, int toMin) => (
  stage: stage,
  from: _bed.add(Duration(minutes: fromMin)),
  to: _bed.add(Duration(minutes: toMin)),
);

final _segments = [
  _segment(SleepStage.light, 0, 60),
  _segment(SleepStage.deep, 60, 150),
  _segment(SleepStage.awake, 150, 160),
  _segment(SleepStage.light, 160, 360),
  _segment(SleepStage.rem, 360, 480),
];

final _staged = SleepRecord(
  dateIso: sleepPageIso,
  totalHours: 7.83,
  bedtime: _bed,
  wakeTime: _wake,
  stages: const SleepStageBreakdown(
    deepMinutes: 90,
    remMinutes: 120,
    lightMinutes: 260,
    awakeMinutes: 10,
  ),
);

void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  group('the ring', () {
    test('draws one arc per stretch, covering bedtime to wake-up', () {
      final picture = nightPictureFor(_staged, _segments);
      final painter = SleepRingPainter(
        picture: picture,
        goalFraction: 1,
        track: const Color(0x00000000),
        tick: const Color(0x00000000),
      );

      final arcs = painter.arcs;
      expect(arcs, hasLength(5));
      final drawn = arcs.fold(0.0, (sum, a) => sum + a.sweep);
      expect(
        drawn,
        closeTo(arcs.last.from + arcs.last.sweep - arcs.first.from, 1e-6),
      );
      // Deep ran 90 of the 480 minutes.
      expect(arcs[1].sweep / drawn, closeTo(90 / 480, 1e-6));
    });

    test('a night logged by hand fills only as far as its hours reach', () {
      SleepRingPainter at(double fraction) => SleepRingPainter(
        picture: const UntimedNight(),
        goalFraction: fraction,
        track: const Color(0x00000000),
        tick: const Color(0x00000000),
      );

      expect(at(0).arcs, isEmpty);
      expect(
        at(0.5).arcs.single.sweep * 2,
        closeTo(at(1).arcs.single.sweep, 1e-9),
      );
      expect(at(2).arcs.single.sweep, at(1).arcs.single.sweep);
    });

    test(
      'draws in the stage colours it is given, and repaints for new ones',
      () {
        final picture = TimedNight(from: _bed, to: _wake);
        SleepRingPainter at(HxSleepStages stages) => SleepRingPainter(
          picture: picture,
          goalFraction: 1,
          track: const Color(0x00000000),
          tick: const Color(0x00000000),
          stages: stages,
        );

        expect(
          at(HxSleepStages.sageDay).arcs.single.color,
          const Color(0xFF9DB8A3),
        );
        expect(
          at(HxSleepStages.sageNight).shouldRepaint(at(HxSleepStages.sageDay)),
          isTrue,
        );
        expect(
          at(HxSleepStages.sageDay).shouldRepaint(at(HxSleepStages.sageDay)),
          isFalse,
        );
      },
    );
  });

  group('last night', () {
    testWidgets('a staged night shows the ring, timeline and stage tiles', (
      tester,
    ) async {
      await pumpSleepPage(
        tester,
        prefs: prefs,
        record: _staged,
        segments: _segments,
      );

      expect(find.byType(SleepRing), findsOneWidget);
      expect(find.byType(SleepTimelineCard), findsOneWidget);
      expect(find.byType(SleepStageTiles), findsOneWidget);
      expect(find.text('Last night'), findsOneWidget);
      expect(find.textContaining('No sleep stages'), findsNothing);
    });

    testWidgets('a night without stages says so and invents none', (
      tester,
    ) async {
      await pumpSleepPage(
        tester,
        prefs: prefs,
        record: SleepRecord(
          dateIso: sleepPageIso,
          totalHours: 7.5,
          bedtime: _bed,
          wakeTime: _wake,
        ),
      );

      expect(
        find.text('No sleep stages were recorded for this night.'),
        findsOneWidget,
      );
      expect(find.byType(SleepTimelineCard), findsNothing);
      expect(find.byType(SleepStageTiles), findsNothing);
    });

    testWidgets('a night with nothing recorded offers to log it', (
      tester,
    ) async {
      await pumpSleepPage(tester, prefs: prefs);

      expect(find.text('No sleep recorded for this night.'), findsOneWidget);
      expect(find.byType(SleepSummaryCard), findsNothing);
      expect(find.byType(SleepWeightliftingImpactCard), findsNothing);
      expect(find.text("FOR TODAY'S TRAINING"), findsNothing);
    });
  });

  group('why', () {
    testWidgets('opens what was seen, how sure it is and the sources', (
      tester,
    ) async {
      await pumpSleepPage(
        tester,
        prefs: prefs,
        record: _staged,
        report: buildSleepReport(
          deviations: const [
            MetricDeviation(
              metric: SleepMetric.hrv,
              status: DeviationStatus.normal,
              value: 4.0943445622221,
              usualRange: (low: 3.9512437185814, high: 4.158883083359672),
            ),
          ],
        ),
      );

      await tester.tap(find.text('Why? See what we saw'));
      await tester.pumpAndSettle();

      expect(find.text('HRV 60 ms'), findsOneWidget);
      expect(find.text('Your usual: 52–64 ms'), findsOneWidget);
      expect(find.text('HOW SURE ARE WE?'), findsOneWidget);
      expect(find.text('What is HRV?'), findsOneWidget);

      await tester.ensureVisible(find.text('The science behind it'));
      await tester.tap(find.text('The science behind it'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Source: '), findsWidgets);
    });

    testWidgets('a finding keeps its numbers behind its own button', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SleepInsightsSection(
              insights: [
                SleepInsight(
                  id: 'a',
                  kind: InsightKind.lastNight,
                  certainty: InsightCertainty.measured,
                  priority: 1,
                  title: 'Awake more than usual',
                  body: 'You were awake more last night.',
                  evidence: ['48 min awake, usually 20–30'],
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.text('48 min awake, usually 20–30'), findsNothing);
      await tester.tap(find.text('Why?'));
      await tester.pumpAndSettle();
      expect(find.text('48 min awake, usually 20–30'), findsOneWidget);
    });
  });

  group('no repeats', () {
    const debt = SleepInsight(
      id: 'debt',
      kind: InsightKind.debt,
      certainty: InsightCertainty.measured,
      priority: 1,
      title: 'You are behind on sleep',
      body: 'About 3h behind.',
    );

    testWidgets('sleep debt is said once, by its own card', (tester) async {
      await pumpSleepPage(
        tester,
        prefs: prefs,
        report: buildSleepReport(insights: const [debt], debtHours: 3),
      );

      expect(find.byType(SleepDebtCard), findsOneWidget);
      expect(find.text('You are behind on sleep'), findsNothing);
    });

    testWidgets('switching the debt card off gives the finding back', (
      tester,
    ) async {
      final container = await pumpSleepPage(
        tester,
        prefs: prefs,
        report: buildSleepReport(insights: const [debt], debtHours: 3),
      );

      await tester.tap(find.text('Adjust cards'));
      await tester.pumpAndSettle();
      final row = find.ancestor(
        of: find.text("Sleep you're missing"),
        matching: find.byType(Row),
      );
      final toggle = find.descendant(
        of: row.first,
        matching: find.byType(Switch),
      );
      await tester.ensureVisible(toggle);
      await tester.tap(toggle);
      await tester.pumpAndSettle();

      expect(find.byType(SleepDebtCard), findsNothing);
      expect(find.text('You are behind on sleep'), findsOneWidget);
      // Saved: the next start of the app reads the same layout.
      expect(prefs.getString('sleep_layout_v1'), contains('debt:0'));
      expect(container.read(sleepLayoutProvider), isNotNull);
    });
  });

  group('training', () {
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

    testWidgets('the lifting suggestion sits behind Training details', (
      tester,
    ) async {
      await pumpSleepPage(
        tester,
        prefs: prefs,
        record: SleepRecord.fromHours(dateIso: sleepPageIso, totalHours: 5),
      );

      expect(find.byType(SleepWeightliftingImpactCard), findsNothing);
      await tester.tap(find.text('Training details').first);
      await tester.pumpAndSettle();
      expect(find.byType(SleepWeightliftingImpactCard), findsOneWidget);
    });

    testWidgets('the training meter agrees with a good score', (tester) async {
      final record = SleepRecord.fromHours(
        dateIso: sleepPageIso,
        totalHours: 6.5,
      );
      await pumpSleepPage(
        tester,
        prefs: prefs,
        record: record,
        overrides: [
          sleepScoreProvider(record).overrideWithValue(
            const SleepRecoveryScore(
              score: 81,
              category: SleepRecoveryCategory.prime,
              title: 'Good night',
              description: 'A solid night. Train as planned.',
            ),
          ),
        ],
      );

      expect(
        find.text('Good sleep, but short: fewer sets today'),
        findsOneWidget,
      );
    });
  });

  group('the page', () {
    testWidgets(
      'SleepTrackingView responds to swipe gestures to change selected date',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final morning = DateTime(2026, 12, 9, 9);
        final container = ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            clockProvider.overrideWithValue(FakeClock(morning)),
            fixedSleepDayAt(morning),
            selectedSleepRecordProvider.overrideWith(
              (ref) => Stream.value(null),
            ),
            todaySleepProvider.overrideWith((ref) => Stream.value(null)),
            sleepHistoryProvider(
              sleepTrendHistoryDays,
            ).overrideWith((ref) => Stream.value([])),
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
