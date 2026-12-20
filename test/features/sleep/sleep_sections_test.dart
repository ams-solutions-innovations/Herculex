import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/features/dashboard/presentation/widgets/sleep_steps_cards.dart';
import 'package:herculex/features/settings/application/clock_format_provider.dart';
import 'package:herculex/features/sleep/application/night_vitals_access_provider.dart';
import 'package:herculex/features/sleep/application/sleep_intelligence_providers.dart';
import 'package:herculex/features/sleep/application/sleep_page_providers.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/sleep/domain/intelligence/day_exposure.dart';
import 'package:herculex/features/sleep/domain/intelligence/intelligence_params.dart';
import 'package:herculex/features/sleep/domain/intelligence/metric_deviation.dart';
import 'package:herculex/features/sleep/domain/intelligence/personal_patterns.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_insight.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_intelligence_report.dart';
import 'package:herculex/features/sleep/domain/intelligence/tonight_outlook.dart';
import 'package:herculex/features/sleep/domain/sleep_lifting_correlation.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';
import 'package:herculex/features/sleep/domain/sleep_tag.dart';
import 'package:herculex/features/sleep/presentation/sheets/sleep_vitals_access_sheet.dart';
import 'package:herculex/features/sleep/presentation/views/sleep_tracking_view.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_evening_tags_row.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_insights_section.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_patterns_card.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_tonight_outlook_card.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_vitals_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
import '../../support/fixed_sleep_day.dart';
import '../../support/sleep_report_fixture.dart';

SleepInsight _insight(int n) => SleepInsight(
  id: 'i$n',
  kind: InsightKind.lastNight,
  certainty: InsightCertainty.measured,
  priority: 100 - n,
  title: 'Finding $n',
  body: 'What finding $n says.',
);

SleepIntelligenceReport _report({
  List<SleepInsight> insights = const [],
  TonightOutlook? outlook,
  List<PersonalPattern> patterns = const [],
  List<MetricDeviation> deviations = const [],
  Set<DayExposure> dayBefore = const {},
}) => buildSleepReport(
  insights: insights,
  outlook: outlook,
  patterns: patterns,
  deviations: deviations,
  dayBefore: dayBefore,
);

PersonalPattern _pattern({
  PatternStrength strength = PatternStrength.consistent,
}) => PersonalPattern(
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
  strength: strength,
);

MetricDeviation _hrv({
  DeviationStatus status = DeviationStatus.normal,
  int nightsUntilReady = 0,
}) => MetricDeviation(
  metric: SleepMetric.hrv,
  status: status,
  value: 4.0943445622221, // ln 60
  z: 0.2,
  nightsUntilReady: nightsUntilReady,
  usualRange: status == DeviationStatus.calibrating
      ? null
      : (low: 3.9512437185814, high: 4.158883083359672), // ln 52 – ln 64
  baseline: null,
);

Widget _app(Widget child, {List<Override> overrides = const []}) =>
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    );

void main() {
  group('insights', () {
    testWidgets('insights show at most three until expanded', (tester) async {
      await tester.pumpWidget(
        _app(
          SleepInsightsSection(
            insights: [for (var i = 1; i <= 5; i++) _insight(i)],
          ),
        ),
      );

      expect(find.text('Finding 3'), findsOneWidget);
      expect(find.text('Finding 4'), findsNothing);

      await tester.tap(find.text('Show all (5)'));
      await tester.pump();

      expect(find.text('Finding 5'), findsOneWidget);
      expect(find.text('Show less'), findsOneWidget);
    });

    testWidgets('three insights need no Show all', (tester) async {
      await tester.pumpWidget(
        _app(
          SleepInsightsSection(
            insights: [for (var i = 1; i <= 3; i++) _insight(i)],
          ),
        ),
      );

      expect(find.textContaining('Show all'), findsNothing);
    });
  });

  group('evening tags', () {
    late SharedPreferences prefs;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
    });

    Widget row({Set<DayExposure> dayBefore = const {}, bool use24h = false}) =>
        _app(
          SleepEveningTagsRow(
            nightIso: '2026-12-09',
            dayBefore: dayBefore,
            use24h: use24h,
          ),
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        );

    testWidgets('tapping a tag saves it for the selected night', (
      tester,
    ) async {
      await tester.pumpWidget(row());
      await tester.pump();

      await tester.tap(find.text('Alcohol'));
      await tester.pump();

      final saved = ProviderScope.containerOf(
        tester.element(find.byType(SleepEveningTagsRow)),
      ).read(sleepTagsRepositoryProvider);
      expect(saved.tagsFor('2026-12-09'), {SleepTag.alcohol});
      expect(saved.tagsFor('2026-12-08'), isEmpty);

      await tester.tap(find.text('Alcohol'));
      await tester.pump();
      expect(saved.tagsFor('2026-12-09'), isEmpty);
    });

    testWidgets('a tag the logs show is marked from your log', (tester) async {
      await tester.pumpWidget(row(dayBefore: {DayExposure.alcohol}));
      await tester.pump();

      expect(find.text('from your log'), findsOneWidget);

      await tester.tap(find.text('Alcohol'));
      await tester.pump();

      expect(find.text('from your log'), findsNothing);
    });

    testWidgets('the caffeine tag follows the clock setting', (tester) async {
      await tester.pumpWidget(row());
      expect(find.text('Caffeine after 2 pm'), findsOneWidget);

      await tester.pumpWidget(row(use24h: true));
      await tester.pump();
      expect(find.text('Caffeine after 14:00'), findsOneWidget);
    });
  });

  group('vitals', () {
    Widget card({
      List<MetricDeviation> deviations = const [],
      bool hasAccess = true,
      VoidCallback? onAdd,
    }) => _app(
      SleepVitalsCard(
        deviations: deviations,
        hasAccess: hasAccess,
        onAddVitals: onAdd ?? () {},
      ),
    );

    testWidgets('vitals card shows the usual range', (tester) async {
      await tester.pumpWidget(card(deviations: [_hrv()]));

      expect(find.text('HRV'), findsOneWidget);
      expect(find.text('60 ms'), findsOneWidget);
      expect(find.text('Last night · your usual 52–64 ms'), findsOneWidget);
      expect(find.text('In your usual range'), findsOneWidget);
    });

    testWidgets('vitals card shows nights left while learning', (tester) async {
      await tester.pumpWidget(
        card(
          deviations: [
            _hrv(status: DeviationStatus.calibrating, nightsUntilReady: 6),
          ],
        ),
      );

      expect(find.text('Learning your normal: 6 more nights'), findsOneWidget);
      expect(find.textContaining('your usual'), findsNothing);
    });

    testWidgets('a device with no history yet says so', (tester) async {
      await tester.pumpWidget(
        card(
          deviations: [
            _hrv(
              status: DeviationStatus.calibrating,
              nightsUntilReady: SleepIntelligenceParams.minBaselineNights,
            ),
          ],
        ),
      );

      expect(find.textContaining('New device or first nights'), findsOneWidget);
    });

    testWidgets('a night off its usual is called out', (tester) async {
      await tester.pumpWidget(
        card(deviations: [_hrv(status: DeviationStatus.low)]),
      );

      expect(find.text('Lower than usual'), findsOneWidget);
    });

    testWidgets(
      'no access shows the add vitals card and its sheet has one Continue button',
      (tester) async {
        var taps = 0;
        await tester.pumpWidget(card(hasAccess: false, onAdd: () => taps++));

        await tester.tap(find.text('Add overnight vitals'));
        expect(taps, 1);

        await tester.pumpWidget(_app(const SleepVitalsAccessSheet()));
        await tester.pump();

        expect(
          find.text('See what your nights do to your body'),
          findsOneWidget,
        );
        expect(find.text('HRV'), findsOneWidget);
        expect(find.text('Breathing rate'), findsOneWidget);
        expect(find.text('Blood oxygen'), findsOneWidget);
        expect(find.text('Wrist temperature'), findsOneWidget);
        expect(find.widgetWithText(FilledButton, 'Continue'), findsOneWidget);
        expect(find.byType(FilledButton), findsOneWidget);
        expect(find.byType(TextButton), findsNothing);
      },
    );

    testWidgets('with access and no data the card says so', (tester) async {
      await tester.pumpWidget(card());

      expect(find.text('Add overnight vitals'), findsNothing);
      expect(
        find.text('No overnight vitals were recorded for this night.'),
        findsOneWidget,
      );
    });
  });

  group('patterns', () {
    testWidgets('patterns card shows how many nights back each pattern', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          SleepPatternsCard(
            patterns: [
              _pattern(),
              _pattern(strength: PatternStrength.emerging),
            ],
          ),
        ),
      );

      expect(find.textContaining('Held on 6 of 8 nights.'), findsNWidgets(2));
      expect(find.text('Clear pattern'), findsOneWidget);
      expect(find.text('Early sign'), findsOneWidget);
      expect(find.textContaining('sleeping heart rate'), findsWidgets);
    });

    testWidgets(
      'a trial button shows only when the pattern goes with worse sleep',
      (tester) async {
        PersonalPattern? tried;
        await tester.pumpWidget(
          _app(
            SleepPatternsCard(patterns: [_pattern()], onTry: (p) => tried = p),
          ),
        );

        await tester.tap(find.text('Try it for 10 nights'));
        expect(tried, isNotNull);

        await tester.pumpWidget(
          _app(SleepPatternsCard(patterns: [_pattern()])),
        );
        expect(find.text('Try it for 10 nights'), findsNothing);
      },
    );

    testWidgets('no patterns says what they need', (tester) async {
      await tester.pumpWidget(_app(const SleepPatternsCard(patterns: [])));

      expect(find.textContaining('None yet'), findsOneWidget);
    });
  });

  group('page', () {
    late SharedPreferences prefs;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
    });

    Future<void> pumpPage(
      WidgetTester tester, {
      required Map<String, SleepIntelligenceReport> reports,
      required DateTime selected,
    }) async {
      tester.view.physicalSize = const Size(900, 9000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          clockProvider.overrideWithValue(FakeClock(DateTime(2026, 12, 9, 16))),
          fixedSleepDayAt(DateTime(2026, 12, 9, 16)),
          use24HourClockProvider.overrideWithValue(true),
          selectedSleepDateProvider.overrideWith((ref) => selected),
          selectedSleepRecordProvider.overrideWith((ref) => Stream.value(null)),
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
          nightVitalsAccessProvider.overrideWith((ref) async => true),
          for (final e in reports.entries)
            sleepIntelligenceProvider(
              e.key,
            ).overrideWith((ref) async => e.value),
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
    }

    final outlook = TonightOutlook(
      exposuresToday: const {},
      expected: const [],
      research: const [],
      suggestedBedtime: DateTime(2026, 12, 9, 22, 30),
      debtHours: 0,
      suggestions: const [],
    );

    testWidgets('outlook card shows from 15:00 on today only', (tester) async {
      await pumpPage(
        tester,
        reports: {
          '2026-12-09': _report(outlook: outlook),
          '2026-12-08': _report(outlook: outlook),
        },
        selected: DateTime(2026, 12, 9),
      );
      expect(find.byType(SleepTonightOutlookCard), findsOneWidget);
      expect(find.text('Aim for bed by 22:30'), findsOneWidget);

      // The same report on an earlier night: the outlook is for today only.
      await tester.tap(find.byTooltip('Previous night'));
      await tester.pumpAndSettle();
      expect(find.byType(SleepTonightOutlookCard), findsNothing);
      // Let the history check-in subscription close before the test ends.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    });

    testWidgets('an outlook with nothing to show draws no card', (
      tester,
    ) async {
      final empty = TonightOutlook(
        exposuresToday: const {},
        expected: const [],
        research: const [],
        suggestedBedtime: null,
        debtHours: 0.2,
        suggestions: const [],
      );
      expect(SleepTonightOutlookCard.hasContent(empty), isFalse);
      expect(SleepTonightOutlookCard.hasContent(outlook), isTrue);

      await pumpPage(
        tester,
        reports: {'2026-12-09': _report(outlook: empty)},
        selected: DateTime(2026, 12, 9),
      );
      expect(find.byType(SleepTonightOutlookCard), findsNothing);
    });

    testWidgets('no outlook in the report means no outlook card', (
      tester,
    ) async {
      await pumpPage(
        tester,
        reports: {'2026-12-09': _report()},
        selected: DateTime(2026, 12, 9),
      );

      expect(find.byType(SleepTonightOutlookCard), findsNothing);
      expect(find.byType(SleepEveningTagsRow), findsOneWidget);
      expect(find.byType(SleepPatternsCard), findsOneWidget);
      expect(
        find.text(
          "Herculex compares you with your own history. It's coaching, not a "
          'medical device.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('the sections wait quietly for the report', (tester) async {
      await pumpPage(
        tester,
        reports: const {},
        selected: DateTime(2026, 12, 9),
      );

      // No report could be read (the database is not wired in this test): the
      // page still shows what it always showed.
      expect(find.byType(SleepEveningTagsRow), findsNothing);
      expect(find.byType(SleepTrackingView), findsOneWidget);
    });
  });

  group('dashboard', () {
    late SharedPreferences prefs;

    Widget card(List<SleepInsight> insights, SleepRecord record) =>
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            todaySleepProvider.overrideWith((ref) => Stream.value(record)),
            sleepIntelligenceProvider(
              record.dateIso,
            ).overrideWith((ref) async => _report(insights: insights)),
            sleepScoreProvider(record).overrideWithValue(null),
          ],
          child: const MaterialApp(home: Scaffold(body: SleepDashboardCard())),
        );

    final record = SleepRecord.fromHours(dateIso: '2026-12-09', totalHours: 7);

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
    });

    testWidgets('the dashboard sleep card shows the top insight', (
      tester,
    ) async {
      await tester.pumpWidget(card([_insight(1), _insight(2)], record));
      await tester.pump();
      await tester.pump();

      expect(find.text('Finding 1'), findsOneWidget);
      expect(find.text('Finding 2'), findsNothing);
    });

    testWidgets('without an insight it shows the goal', (tester) async {
      await tester.pumpWidget(card(const [], record));
      await tester.pump();
      await tester.pump();

      expect(find.textContaining('Goal 8 h'), findsOneWidget);
    });
  });
}
