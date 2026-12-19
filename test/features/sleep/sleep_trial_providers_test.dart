import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/sleep/application/sleep_intelligence_providers.dart';
import 'package:herculex/features/sleep/data/sleep_trial_repository.dart';
import 'package:herculex/features/sleep/domain/intelligence/day_exposure.dart';
import 'package:herculex/features/sleep/domain/intelligence/iso_day.dart';
import 'package:herculex/features/sleep/domain/intelligence/night_features.dart';
import 'package:herculex/features/sleep/domain/intelligence/personal_patterns.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_insight.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_trial.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
import '../../support/fixed_sleep_day.dart';
import '../../support/test_database.dart';

const _stored = SleepTrial(
  id: 'old',
  avoid: DayExposure.alcohol,
  outcome: PatternOutcome.totalSleep,
  startIso: '2026-12-01',
);

Future<ProviderContainer> _container({
  required DateTime now,
  List<NightFeatures> nights = const [],
  Map<String, Set<DayExposure>> exposures = const {},
  Set<DayExposure> tonight = const {},
  SleepTrial? stored,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  if (stored != null) await SleepTrialRepository(prefs).save(stored);
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      clockProvider.overrideWithValue(FakeClock(now)),
      fixedSleepDayAt(now),
      nightFeaturesProvider.overrideWith((ref) => Stream.value(nights)),
      dayExposuresProvider.overrideWith((ref) async => exposures),
      tonightExposuresProvider.overrideWith((ref) async => tonight),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

SleepTrialController _controller(ProviderContainer c) =>
    c.read(sleepTrialProvider.notifier);

void main() {
  final today = DateTime(2026, 12, 9, 20);

  group('starting a trial', () {
    test('it is stored and begins with tomorrow night', () async {
      final c = await _container(now: today);

      final trial = await _controller(
        c,
      ).start(avoid: DayExposure.alcohol, outcome: PatternOutcome.sleepingHr);

      expect(trial?.startIso, '2026-12-10');
      expect(trial?.avoid, DayExposure.alcohol);
      expect(c.read(sleepTrialProvider)?.id, trial?.id);
      expect(
        SleepTrialRepository(c.read(sharedPreferencesProvider)).current()?.id,
        trial?.id,
      );
    });

    test('it waits a night when today already had the exposure', () async {
      final c = await _container(now: today, tonight: {DayExposure.alcohol});

      final trial = await _controller(
        c,
      ).start(avoid: DayExposure.alcohol, outcome: PatternOutcome.sleepingHr);

      expect(trial?.startIso, '2026-12-11');
    });

    test('one trial at a time', () async {
      final c = await _container(now: today);
      final first = await _controller(
        c,
      ).start(avoid: DayExposure.alcohol, outcome: PatternOutcome.sleepingHr);

      final second = await _controller(c).start(
        avoid: DayExposure.lateCaffeine,
        outcome: PatternOutcome.totalSleep,
      );

      expect(first, isNotNull);
      expect(second, isNull);
      expect(c.read(sleepTrialProvider)?.avoid, DayExposure.alcohol);
    });

    test('a finished trial can be replaced', () async {
      // The stored trial ended on 12-10 or before and found no kept nights.
      final c = await _container(now: today, stored: _stored);

      final trial = await _controller(c).start(
        avoid: DayExposure.lateCaffeine,
        outcome: PatternOutcome.totalSleep,
      );

      expect(trial?.avoid, DayExposure.lateCaffeine);
      expect(c.read(sleepTrialProvider)?.id, trial?.id);
    });

    test('something nobody can skip is not offered', () async {
      final c = await _container(now: today);

      final trial = await _controller(c).start(
        avoid: DayExposure.heavyLowerBody,
        outcome: PatternOutcome.totalSleep,
      );

      expect(trial, isNull);
      expect(c.read(sleepTrialProvider), isNull);
    });
  });

  group('the trial on the page', () {
    List<NightFeatures> nights(int from, int to, double minutes) => [
      for (var d = from; d <= to; d++)
        NightFeatures(
          dateIso: addIsoDays('2026-12-01', d),
          totalSleepMin: minutes,
        ),
    ];

    test('nothing without a trial', () async {
      final c = await _container(now: today);

      expect(await c.read(sleepTrialProgressProvider.future), isNull);
    });

    test('a running trial is evaluated as of today', () async {
      final all = nights(-28, 3, 400);
      final c = await _container(
        now: DateTime(2026, 12, 4, 9),
        stored: _stored,
        nights: all,
        exposures: {for (final n in all) n.dateIso: const {}},
      );

      final progress = await c.read(sleepTrialProgressProvider.future);

      expect(progress?.result.status, TrialStatus.running);
      expect(progress?.result.nightsDone, 4);
      expect(progress?.result.nightsKept, 4);
    });

    test('a result is shown for two weeks and then dropped', () async {
      // Trial nights end on 12-10.
      final inTime = await _container(
        now: DateTime(2026, 12, 24, 9),
        stored: _stored,
      );
      expect(await inTime.read(sleepTrialProgressProvider.future), isNotNull);

      final late = await _container(
        now: DateTime(2026, 12, 25, 9),
        stored: _stored,
      );
      expect(await late.read(sleepTrialProgressProvider.future), isNull);
    });
  });

  group('the trial among the insights', () {
    late AppDatabase db;
    late ProviderContainer container;

    setUp(() async {
      db = await openTestDatabase();
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await SleepTrialRepository(prefs).save(_stored);
      container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          sharedPreferencesProvider.overrideWithValue(prefs),
          clockProvider.overrideWithValue(FakeClock(DateTime(2026, 12, 4, 9))),
          fixedSleepDayAt(DateTime(2026, 12, 4, 9)),
        ],
      );
    });

    tearDown(() async {
      container.dispose();
      await db.close();
    });

    Future<List<InsightKind>> kinds(String iso) async {
      final sub = container.listen(sleepIntelligenceProvider(iso), (_, _) {});
      final report = await container.read(
        sleepIntelligenceProvider(iso).future,
      );
      sub.close();
      return [for (final i in report.insights) i.kind];
    }

    test("today's report carries it and an older night's does not", () async {
      expect(await kinds('2026-12-04'), contains(InsightKind.trial));
      expect(await kinds('2026-12-03'), isNot(contains(InsightKind.trial)));
    });
  });
}
