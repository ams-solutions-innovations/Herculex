// The clock becomes a sleep day in one provider. These read it with the real
// database behind it (a sleep that ended at 02:00, tonight's outlook) and with
// fake time (the moments it changes).

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/sleep/application/sleep_intelligence_providers.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/sleep/domain/intelligence/day_exposure.dart';
import 'package:herculex/features/sleep/domain/sleep_day.dart';
import 'package:herculex/features/sleep/domain/sleep_kinds.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
import '../../support/test_database.dart';

void main() {
  group('with a database', () {
    late AppDatabase db;
    late ProviderContainer container;

    Future<void> open(DateTime now) async {
      db = await openTestDatabase();
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          sharedPreferencesProvider.overrideWithValue(prefs),
          clockProvider.overrideWithValue(FakeClock(now)),
        ],
      );
    }

    tearDown(() async {
      container.dispose();
      await db.close();
    });

    Future<void> sample(String dateIso, String kind, double value) => db
        .into(db.healthSamples)
        .insert(
          HealthSamplesCompanion.insert(
            dateIso: dateIso,
            kind: kind,
            value: value,
          ),
        );

    /// A night filed under [dateIso], from [bed] to [wake].
    Future<void> night(String dateIso, DateTime bed, DateTime wake) async {
      final hours = wake.difference(bed).inMinutes / 60;
      await sample(dateIso, SleepKinds.hours, hours);
      await sample(
        dateIso,
        SleepKinds.bedtime,
        bed.millisecondsSinceEpoch.toDouble(),
      );
      await sample(
        dateIso,
        SleepKinds.wakeTime,
        wake.millisecondsSinceEpoch.toDouble(),
      );
    }

    Future<SleepDay> day() async {
      // The sleep record arrives on a stream: let it in, then read.
      final sub = container.listen(sleepDayProvider, (_, _) {});
      await container.read(sleepRecordForNightProvider('2026-12-10').future);
      final result = container.read(sleepDayProvider);
      sub.close();
      return result;
    }

    test('at 00:30 it is still the evening of the date before', () async {
      await open(DateTime(2026, 12, 10, 0, 30));

      final result = await day();

      expect(result.date, DateTime(2026, 12, 9));
      expect(result.phase, SleepDayPhase.evening);
    });

    test('a night that ended at 02:00 starts the morning', () async {
      await open(DateTime(2026, 12, 10, 2, 30));
      await night(
        '2026-12-10',
        DateTime(2026, 12, 9, 22),
        DateTime(2026, 12, 10, 2),
      );

      final result = await day();

      expect(result.date, DateTime(2026, 12, 10));
      expect(result.phase, SleepDayPhase.morning);
    });

    test('a nap in the small hours does not', () async {
      await open(DateTime(2026, 12, 10, 1, 30));
      await night(
        '2026-12-10',
        DateTime(2026, 12, 10, 0, 20),
        DateTime(2026, 12, 10, 1, 10),
      );

      final result = await day();

      expect(result.date, DateTime(2026, 12, 9));
      expect(result.phase, SleepDayPhase.evening);
    });

    test('at 04:01 it is the morning of the new date', () async {
      await open(DateTime(2026, 12, 10, 4, 1));

      final result = await day();

      expect(result.date, DateTime(2026, 12, 10));
      expect(result.phase, SleepDayPhase.morning);
    });

    group("tonight's outlook", () {
      Future<void> lagerOn(String dateIso) async {
        await db.into(db.recipes).insert(RecipesCompanion.insert(name: 'Test'));
        await db
            .into(db.foodEntries)
            .insert(
              FoodEntriesCompanion.insert(
                dateIso: dateIso,
                meal: 'dinner',
                recipeId: const Value(1),
                snapshotBasis: const Value('recipe'),
                snapshotName: const Value('Lager'),
                snapshotKcal: const Value(150),
              ),
            );
      }

      Future<DayExposureOutlook> outlookOf(String nightIso) async {
        final sub = container.listen(
          sleepIntelligenceProvider(nightIso),
          (_, _) {},
        );
        final report = await container.read(
          sleepIntelligenceProvider(nightIso).future,
        );
        sub.close();
        return (
          present: report.outlook != null,
          exposures: report.outlook?.exposuresToday ?? const {},
        );
      }

      for (final at in [
        DateTime(2026, 12, 10, 0, 1),
        DateTime(2026, 12, 10, 0, 30),
        DateTime(2026, 12, 10, 3, 59),
      ]) {
        test('at ${at.hour}:${at.minute.toString().padLeft(2, '0')} '
            "it is still the evening's, with the day's drinks", () async {
          await open(at);
          await lagerOn('2026-12-09');

          final evening = await outlookOf('2026-12-09');
          final newDate = await outlookOf('2026-12-10');

          expect(evening.present, isTrue);
          expect(evening.exposures, contains(DayExposure.alcohol));
          expect(newDate.present, isFalse);
        });
      }

      test('at 04:01 there is no outlook for last evening', () async {
        await open(DateTime(2026, 12, 10, 4, 1));
        await lagerOn('2026-12-09');

        expect((await outlookOf('2026-12-09')).present, isFalse);
        expect((await outlookOf('2026-12-10')).present, isFalse);
      });

      test('once a night has ended the outlook is gone', () async {
        await open(DateTime(2026, 12, 10, 2, 30));
        await lagerOn('2026-12-09');
        await night(
          '2026-12-10',
          DateTime(2026, 12, 9, 22),
          DateTime(2026, 12, 10, 2),
        );
        // Read the day first: the report follows it.
        await day();

        expect((await outlookOf('2026-12-09')).present, isFalse);
      });
    });
  });

  group('as the clock moves', () {
    // testWidgets for its fake time: pumping a duration fires the provider's
    // timer. The container is disposed inside the test, so no timer outlives it.
    ProviderContainer openAt(FakeClock clock) => ProviderContainer(
      overrides: [
        clockProvider.overrideWithValue(clock),
        sleepRecordForNightProvider.overrideWith(
          (ref, night) => Stream.value(null),
        ),
      ],
    );

    testWidgets('it turns to morning at 04:00', (tester) async {
      final clock = FakeClock(DateTime(2026, 12, 10, 3, 59, 30));
      final container = openAt(clock);
      final seen = <SleepDay>[];
      container.listen(sleepDayProvider, (_, next) => seen.add(next));
      await tester.pump();
      expect(container.read(sleepDayProvider).isEvening, isTrue);

      clock.set(DateTime(2026, 12, 10, 4, 0, 1));
      await tester.pump(const Duration(seconds: 31));

      final now = container.read(sleepDayProvider);
      expect(now.date, DateTime(2026, 12, 10));
      expect(now.phase, SleepDayPhase.morning);
      expect(seen, hasLength(1));
      container.dispose();
      await tester.pump();
    });

    testWidgets('it stays the same evening across midnight', (tester) async {
      final clock = FakeClock(DateTime(2026, 12, 9, 23, 59, 30));
      final container = openAt(clock);
      var changes = 0;
      container.listen(sleepDayProvider, (_, _) => changes++);
      await tester.pump();
      final before = container.read(sleepDayProvider);

      clock.set(DateTime(2026, 12, 10, 0, 0, 10));
      await tester.pump(const Duration(seconds: 40));

      final after = container.read(sleepDayProvider);
      expect(after, before);
      expect(after.date, DateTime(2026, 12, 9));
      expect(after.phase, SleepDayPhase.evening);
      expect(changes, 0, reason: 'nothing changed, so nothing is told');
      container.dispose();
      await tester.pump();
    });

    testWidgets('it turns to evening at 15:00', (tester) async {
      final clock = FakeClock(DateTime(2026, 12, 10, 14, 59, 30));
      final container = openAt(clock);
      container.listen(sleepDayProvider, (_, _) {});
      await tester.pump();
      expect(container.read(sleepDayProvider).isMorning, isTrue);

      clock.set(DateTime(2026, 12, 10, 15, 0, 1));
      await tester.pump(const Duration(seconds: 31));

      final now = container.read(sleepDayProvider);
      expect(now.isEvening, isTrue);
      expect(now.date, DateTime(2026, 12, 10));
      container.dispose();
      await tester.pump();
    });

    testWidgets('the selected date follows it', (tester) async {
      final clock = FakeClock(DateTime(2026, 12, 10, 3, 59, 30));
      final container = openAt(clock);
      container.listen(selectedSleepDateProvider, (_, _) {});
      await tester.pump();
      expect(container.read(selectedSleepDateProvider), DateTime(2026, 12, 9));

      clock.set(DateTime(2026, 12, 10, 4, 0, 1));
      await tester.pump(const Duration(seconds: 31));

      expect(container.read(selectedSleepDateProvider), DateTime(2026, 12, 10));
      container.dispose();
      await tester.pump();
    });
  });
}

typedef DayExposureOutlook = ({bool present, Set<DayExposure> exposures});
