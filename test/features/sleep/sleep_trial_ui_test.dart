import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/notifications/in_app_notification_controller.dart';
import 'package:herculex/features/settings/application/clock_format_provider.dart';
import 'package:herculex/features/sleep/application/night_vitals_access_provider.dart';
import 'package:herculex/features/sleep/application/sleep_intelligence_providers.dart';
import 'package:herculex/features/sleep/application/sleep_page_providers.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/sleep/data/sleep_trial_repository.dart';
import 'package:herculex/features/sleep/domain/intelligence/day_exposure.dart';
import 'package:herculex/features/sleep/domain/intelligence/night_features.dart';
import 'package:herculex/features/sleep/domain/intelligence/personal_patterns.dart';
import 'package:herculex/features/sleep/domain/intelligence/tonight_outlook.dart';
import 'package:herculex/features/sleep/domain/sleep_lifting_correlation.dart';
import 'package:herculex/features/sleep/presentation/sheets/sleep_trial_sheet.dart';
import 'package:herculex/features/sleep/presentation/views/sleep_tracking_view.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_patterns_card.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_tonight_outlook_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
import '../../support/fixed_sleep_day.dart';
import '../../support/sleep_report_fixture.dart';

PersonalPattern _pattern({
  DayExposure exposure = DayExposure.alcohol,
  double delta = 6,
}) => PersonalPattern(
  exposure: exposure,
  outcome: PatternOutcome.sleepingHr,
  nWith: 8,
  nWithout: 40,
  medianWith: 58,
  medianWithout: 52,
  delta: delta,
  effectMads: 2.1,
  consistency: 0.75,
  nOnEffectSide: 6,
  pValue: 0.01,
  strength: PatternStrength.consistent,
);

TonightOutlook _outlook(List<PersonalPattern> expected) => TonightOutlook(
  exposuresToday: const {},
  expected: expected,
  research: const [],
  suggestedBedtime: null,
  debtHours: 0,
  suggestions: const [],
);

Widget _app(Widget child) => MaterialApp(
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

const _tryText = 'Try it for 10 nights';

void main() {
  group('the patterns card', () {
    testWidgets('offers a trial only for something a person can skip', (
      tester,
    ) async {
      PersonalPattern? tried;
      await tester.pumpWidget(
        _app(
          SleepPatternsCard(
            patterns: [
              _pattern(),
              _pattern(exposure: DayExposure.trainingDay),
              _pattern(exposure: DayExposure.lateCaffeine, delta: -6),
            ],
            onTry: (p) => tried = p,
          ),
        ),
      );

      // Alcohol with a worse sleeping heart rate. Training day cannot be
      // skipped, and a lower heart rate after caffeine is not worse.
      expect(find.text(_tryText), findsOneWidget);
      await tester.tap(find.text(_tryText));
      expect(tried?.exposure, DayExposure.alcohol);
    });
  });

  group('the outlook card', () {
    testWidgets('puts the trial button under what to expect', (tester) async {
      PersonalPattern? tried;
      await tester.pumpWidget(
        _app(
          SleepTonightOutlookCard(
            outlook: _outlook([
              _pattern(),
              _pattern(exposure: DayExposure.heavyLowerBody),
            ]),
            use24h: true,
            onTry: (p) => tried = p,
          ),
        ),
      );

      // Leg day is shown but cannot be skipped.
      expect(find.text(_tryText), findsOneWidget);
      await tester.tap(find.text(_tryText));
      expect(tried?.exposure, DayExposure.alcohol);
    });

    testWidgets('has no button without a handler', (tester) async {
      await tester.pumpWidget(
        _app(
          SleepTonightOutlookCard(
            outlook: _outlook([_pattern()]),
            use24h: true,
          ),
        ),
      );

      expect(find.text(_tryText), findsNothing);
    });
  });

  group('the sheet', () {
    Future<bool?> open(WidgetTester tester, String tap) async {
      bool? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async =>
                  result = await SleepTrialSheet.show(context, _pattern()),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.textContaining('alcohol'), findsWidgets);
      expect(find.textContaining('sleeping heart rate'), findsWidgets);
      await tester.tap(find.text(tap));
      await tester.pumpAndSettle();
      return result;
    }

    testWidgets('start says yes', (tester) async {
      expect(await open(tester, 'Start trial'), isTrue);
    });

    testWidgets('not now says no', (tester) async {
      expect(await open(tester, 'Not now'), isFalse);
    });
  });

  group('the page', () {
    late SharedPreferences prefs;
    late ProviderContainer container;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
    });

    Future<void> pumpPage(WidgetTester tester) async {
      tester.view.physicalSize = const Size(900, 9000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final report = buildSleepReport(
        night: const NightFeatures(dateIso: '2026-12-09', totalSleepMin: 400),
        patterns: [_pattern()],
        outlook: _outlook([_pattern()]),
      );
      container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          clockProvider.overrideWithValue(FakeClock(DateTime(2026, 12, 9, 16))),
          fixedSleepDayAt(DateTime(2026, 12, 9, 16)),
          use24HourClockProvider.overrideWithValue(true),
          selectedSleepDateProvider.overrideWith(
            (ref) => DateTime(2026, 12, 9),
          ),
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
          nightFeaturesProvider.overrideWith((ref) => Stream.value(const [])),
          dayExposuresProvider.overrideWith((ref) async => const {}),
          tonightExposuresProvider.overrideWith((ref) async => const {}),
          sleepIntelligenceProvider(
            '2026-12-09',
          ).overrideWith((ref) async => report),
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

    testWidgets('trying a pattern starts a trial and hides the buttons', (
      tester,
    ) async {
      await pumpPage(tester);
      expect(find.text(_tryText), findsNWidgets(2));

      await tester.tap(find.text(_tryText).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start trial'));
      await tester.pumpAndSettle();

      final stored = SleepTrialRepository(prefs).current();
      expect(stored?.avoid, DayExposure.alcohol);
      expect(stored?.startIso, '2026-12-10');
      expect(
        container.read(inAppNotificationControllerProvider).current?.value,
        'Trial started: no alcohol for 10 nights.',
      );
      // One trial at a time: nothing else is offered while it runs.
      expect(find.text(_tryText), findsNothing);
      // Let the notice's own timer run out.
      await tester.pump(const Duration(seconds: 12));
    });

    testWidgets('closing the sheet starts nothing', (tester) async {
      await pumpPage(tester);

      await tester.tap(find.text(_tryText).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();

      expect(SleepTrialRepository(prefs).current(), isNull);
      expect(find.text(_tryText), findsNWidgets(2));
    });
  });
}
