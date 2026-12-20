import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health/health.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/health/application/health_providers.dart';
import 'package:herculex/features/health/data/health_grant_store.dart';
import 'package:herculex/features/health/data/health_service.dart';
import 'package:herculex/features/measurements/application/log_bodyweight.dart';
import 'package:herculex/features/measurements/data/measurements_repository.dart';
import 'package:herculex/features/measurements/domain/weigh_in.dart';
import 'package:herculex/features/measurements/presentation/weight_picker_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
import '../../support/fake_health_adapter.dart';
import '../../support/test_database.dart';

void main() {
  group('resolveWeighInTime', () {
    test('a weigh-in time later than now means yesterday', () {
      final at = resolveWeighInTime(
        now: DateTime(2026, 12, 8, 0, 10),
        hour: 23,
        minute: 50,
      );

      expect(at, DateTime(2026, 12, 7, 23, 50));
    });

    test('a time that has already happened today stays today', () {
      expect(
        resolveWeighInTime(now: DateTime(2026, 12, 8, 9), hour: 7, minute: 12),
        DateTime(2026, 12, 8, 7, 12),
      );
    });

    test('this very minute is not in the future', () {
      expect(
        resolveWeighInTime(
          now: DateTime(2026, 12, 8, 9, 30),
          hour: 9,
          minute: 30,
        ),
        DateTime(2026, 12, 8, 9, 30),
      );
    });

    test('the first day of a month steps back into the last one', () {
      expect(
        resolveWeighInTime(
          now: DateTime(2026, 12, 1, 0, 5),
          hour: 23,
          minute: 0,
        ),
        DateTime(2026, 11, 30, 23),
      );
    });
  });

  group('weighInOnDay', () {
    test('a past day keeps the time that was picked', () {
      expect(
        weighInOnDay(
          now: DateTime(2026, 12, 7, 8, 30),
          day: DateTime(2026, 12, 4),
          hour: 22,
          minute: 15,
        ),
        DateTime(2026, 12, 4, 22, 15),
      );
    });

    test('today with a time that has not come yet becomes this minute', () {
      expect(
        weighInOnDay(
          now: DateTime(2026, 12, 7, 8, 30, 40),
          day: DateTime(2026, 12, 7),
          hour: 23,
          minute: 50,
        ),
        DateTime(2026, 12, 7, 8, 30),
      );
    });

    test('a day in the last year steps over the year boundary', () {
      expect(
        weighInOnDay(
          now: DateTime(2026, 1, 2, 9),
          day: DateTime(2025, 12, 31),
          hour: 7,
          minute: 0,
        ),
        DateTime(2025, 12, 31, 7),
      );
    });
  });

  group('saving a weigh-in', () {
    final now = DateTime(2026, 12, 8, 0, 10);
    late AppDatabase db;
    late FakeHealthAdapter health;

    setUp(() async {
      db = await openTestDatabase();
      health = FakeHealthAdapter();
    });
    tearDown(() => db.close());

    Future<void> log(WidgetTester tester, WeighInInput input) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final grants = HealthGrantStore(prefs);
      await grants.remember(true);
      final clock = FakeClock(now);
      late WidgetRef widgetRef;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            clockProvider.overrideWithValue(clock),
            platformCapabilitiesProvider.overrideWithValue(
              const PlatformCapabilities(
                isWeb: false,
                platform: TargetPlatform.iOS,
              ),
            ),
            measurementsRepositoryProvider.overrideWithValue(
              MeasurementsRepository(db),
            ),
            healthServiceProvider.overrideWithValue(
              HealthService(db, clock, health: health, grants: grants),
            ),
          ],
          child: Consumer(
            builder: (context, ref, _) {
              widgetRef = ref;
              return const SizedBox();
            },
          ),
        ),
      );
      await tester.runAsync(() async {
        await logBodyweight(widgetRef, input);
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
    }

    Future<List<BodyMeasurementData>> rows(WidgetTester tester) async =>
        (await tester.runAsync(() => db.select(db.bodyMeasurements).get()))!;

    testWidgets('a weigh-in stores its time and mirrors it to Health at that '
        'time', (tester) async {
      final at = DateTime(2026, 12, 7, 23, 50);
      await log(tester, WeighInInput(kg: 82.4, measuredAt: at));

      final logged = await rows(tester);
      expect(logged.map((r) => (r.dateIso, r.value, r.measuredAt)), [
        ('2026-12-07', 82.4, at),
      ]);
      expect(health.writes, [
        (type: HealthDataType.WEIGHT, value: 82.4, at: at),
      ]);
    });

    testWidgets('a weigh-in forgotten three days ago is filed on that day', (
      tester,
    ) async {
      final at = DateTime(2026, 12, 4, 7, 20);
      await log(tester, WeighInInput(kg: 83.1, measuredAt: at));

      final logged = await rows(tester);
      expect(logged.map((r) => (r.dateIso, r.value, r.measuredAt)), [
        ('2026-12-04', 83.1, at),
      ]);
      expect(health.writes.single.at, at);
    });

    testWidgets('re-logging the same day replaces the value and the time', (
      tester,
    ) async {
      await log(
        tester,
        WeighInInput(kg: 82.4, measuredAt: DateTime(2026, 12, 7, 7, 15)),
      );
      final later = DateTime(2026, 12, 7, 21, 40);
      await log(tester, WeighInInput(kg: 81.9, measuredAt: later));

      final logged = await rows(tester);
      expect(logged, hasLength(1));
      expect(logged.single.value, 81.9);
      expect(logged.single.measuredAt, later);
    });
  });

  group('without a time', () {
    late AppDatabase db;
    late MeasurementsRepository repo;

    setUp(() async {
      db = await openTestDatabase();
      repo = MeasurementsRepository(db);
    });
    tearDown(() => db.close());

    test('a weight without a time stores null and does not crash', () async {
      await repo.logMeasurement(
        dateIso: '2026-12-07',
        metric: 'bodyweight',
        value: 82,
      );

      final row = (await db.select(db.bodyMeasurements).get()).single;
      expect(row.value, 82);
      expect(row.measuredAt, isNull);
    });

    test('a new value without a time is a new, untimed weigh-in', () async {
      await repo.logMeasurement(
        dateIso: '2026-12-07',
        metric: 'bodyweight',
        value: 82,
        measuredAt: DateTime(2026, 12, 7, 7, 15),
      );
      await repo.logMeasurement(
        dateIso: '2026-12-07',
        metric: 'bodyweight',
        value: 81.5,
      );

      final row = (await db.select(db.bodyMeasurements).get()).single;
      expect(row.value, 81.5);
      expect(row.measuredAt, isNull);
    });

    test('correcting a value keeps the time it was taken', () async {
      final at = DateTime(2026, 12, 7, 7, 15);
      await repo.logMeasurement(
        dateIso: '2026-12-07',
        metric: 'bodyweight',
        value: 82,
        measuredAt: at,
      );
      final id = (await db.select(db.bodyMeasurements).get()).single.id;

      await repo.updateMeasurement(id: id, value: 81.8);

      final row = (await db.select(db.bodyMeasurements).get()).single;
      expect(row.value, 81.8);
      expect(row.measuredAt, at);
    });
  });

  group('editing a weigh-in\'s day and time', () {
    late AppDatabase db;
    late MeasurementsRepository repo;

    setUp(() async {
      db = await openTestDatabase();
      repo = MeasurementsRepository(db);
    });
    tearDown(() => db.close());

    test(
      'moves the entry to the new day and time, keeping its identity',
      () async {
        await repo.logMeasurement(
          dateIso: '2026-12-07',
          metric: 'bodyweight',
          value: 82,
          measuredAt: DateTime(2026, 12, 7, 7, 15),
        );
        final before = (await db.select(db.bodyMeasurements).get()).single;

        await repo.updateMeasurement(
          id: before.id,
          value: 81.6,
          measuredAt: DateTime(2026, 12, 5, 21, 40),
        );

        final row = (await db.select(db.bodyMeasurements).get()).single;
        expect(row.id, before.id);
        expect(row.syncUuid, before.syncUuid);
        expect(row.value, 81.6);
        expect(row.dateIso, '2026-12-05');
        expect(row.measuredAt, DateTime(2026, 12, 5, 21, 40));
      },
    );

    test(
      'moving onto a day that has a weigh-in replaces it, as logging would',
      () async {
        await repo.logMeasurement(
          dateIso: '2026-12-05',
          metric: 'bodyweight',
          value: 83,
          measuredAt: DateTime(2026, 12, 5, 8),
        );
        await repo.logMeasurement(
          dateIso: '2026-12-07',
          metric: 'bodyweight',
          value: 82,
          measuredAt: DateTime(2026, 12, 7, 7),
        );
        final moving = (await repo.watchMetric('bodyweight').first).last;

        await repo.updateMeasurement(
          id: moving.id,
          value: 82,
          measuredAt: DateTime(2026, 12, 5, 22),
        );

        final active = await repo.watchMetric('bodyweight').first;
        expect(active, hasLength(1));
        expect(active.single.id, moving.id);
        expect(active.single.dateIso, '2026-12-05');
      },
    );

    test('a value-only correction still leaves day and time alone', () async {
      await repo.logMeasurement(
        dateIso: '2026-12-07',
        metric: 'bodyweight',
        value: 82,
        measuredAt: DateTime(2026, 12, 7, 7, 15),
      );
      final id = (await db.select(db.bodyMeasurements).get()).single.id;
      await repo.updateMeasurement(id: id, value: 81);
      final row = (await db.select(db.bodyMeasurements).get()).single;
      expect(row.dateIso, '2026-12-07');
      expect(row.measuredAt, DateTime(2026, 12, 7, 7, 15));
    });

    test('the profile follows the latest weigh-in after a move', () async {
      await repo.logMeasurement(
        dateIso: '2026-12-01',
        metric: 'bodyweight',
        value: 80,
      );
      await repo.logMeasurement(
        dateIso: '2026-12-07',
        metric: 'bodyweight',
        value: 90,
      );
      final newest = (await repo.watchMetric('bodyweight').first).last;
      await repo.updateMeasurement(
        id: newest.id,
        value: 90,
        measuredAt: DateTime(2026, 11, 20, 8),
      );
      expect(await repo.latestBodyweightKg(), 80);
    });
  });

  group('the weight sheet', () {
    final now = DateTime(2026, 12, 7, 8, 30);

    Future<List<WeighInInput?>> open(WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final results = <WeighInInput?>[];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            clockProvider.overrideWithValue(FakeClock(now)),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () async => results.add(
                    await WeightPickerSheet.show(context, initialKg: 80),
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      return results;
    }

    testWidgets('shows when the weight was taken, by default now', (
      tester,
    ) async {
      await open(tester);

      expect(find.text('Weighed at'), findsOneWidget);
      expect(find.text('8:30 AM'), findsOneWidget);
    });

    testWidgets('shows the day, today by default', (tester) async {
      await open(tester);

      expect(find.text('Weighed on'), findsOneWidget);
      expect(find.text('Today'), findsOneWidget);
    });

    testWidgets('picking an earlier day logs for that day at the same time', (
      tester,
    ) async {
      final results = await open(tester);

      await tester.tap(find.text('Weighed on'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('3'));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.text('Thu, 3 Dec'), findsOneWidget);
      expect(find.text('8:30 AM'), findsOneWidget);

      await tester.tap(find.text('Save 80.0 kg'));
      await tester.pumpAndSettle();
      expect(results.single?.measuredAt, DateTime(2026, 12, 3, 8, 30));
    });

    testWidgets('the day after today cannot be picked', (tester) async {
      await open(tester);

      await tester.tap(find.text('Weighed on'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('8'));
      await tester.pumpAndSettle();

      // Still the date picker, its OK button not moving the day.
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.text('Today'), findsOneWidget);
    });

    testWidgets('saving hands back the weight and that time', (tester) async {
      final results = await open(tester);

      await tester.tap(find.text('Save 80.0 kg'));
      await tester.pumpAndSettle();

      expect(results.single?.kg, closeTo(80, 0.001));
      expect(results.single?.measuredAt, now);
    });

    testWidgets('cancelling hands back nothing', (tester) async {
      final results = await open(tester);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(results, [null]);
    });
  });

  group('the weight sheet editing an entry', () {
    testWidgets(
      'starts on the entry\'s own day and time, with no photo slots',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final results = <WeighInInput?>[];
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              clockProvider.overrideWithValue(
                FakeClock(DateTime(2026, 12, 7, 8, 30)),
              ),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: Builder(
                  builder: (context) => ElevatedButton(
                    onPressed: () async => results.add(
                      await WeightPickerSheet.show(
                        context,
                        initialKg: 80,
                        initialMeasuredAt: DateTime(2026, 12, 3, 21, 5),
                        title: 'Edit weight',
                        allowPhotos: false,
                      ),
                    ),
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();

        expect(find.text('Edit weight'), findsOneWidget);
        // The header names the entry's day, not today.
        expect(find.text('Thursday, Dec 3'), findsOneWidget);
        expect(find.text('Thu, 3 Dec'), findsOneWidget);
        expect(find.text('9:05 PM'), findsOneWidget);
        expect(find.text('Scale'), findsNothing);
        expect(find.text('Body'), findsNothing);

        await tester.tap(find.text('Save 80.0 kg'));
        await tester.pumpAndSettle();
        expect(results.single?.measuredAt, DateTime(2026, 12, 3, 21, 5));
      },
    );
  });
}
