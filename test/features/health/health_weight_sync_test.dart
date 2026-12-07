import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health/health.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/health/application/health_providers.dart';
import 'package:herculex/features/health/application/health_weight_sync.dart';
import 'package:herculex/features/health/data/health_adapter.dart';
import 'package:herculex/features/health/data/health_service.dart';
import 'package:herculex/features/profile/data/local_profile_repository.dart';
import 'package:herculex/features/profile/domain/profile.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/test_database.dart';

class _FixedClock implements Clock {
  const _FixedClock(this.fixed);
  final DateTime fixed;

  @override
  DateTime now() => fixed;
}

/// Only the reads the weight import makes.
class _WeightsAdapter implements HealthAdapter {
  List<(DateTime, double)> weights = [];
  Object? error;

  @override
  Future<void> configure() async {}

  @override
  Future<List<HealthDataPoint>> getHealthDataFromTypes({
    required List<HealthDataType> types,
    required DateTime startTime,
    required DateTime endTime,
  }) async {
    if (error != null) throw error!;
    return [
      for (final (at, kg) in weights)
        if (!at.isBefore(startTime) && !at.isAfter(endTime))
          HealthDataPoint(
            uuid: '$at',
            value: NumericHealthValue(numericValue: kg),
            type: HealthDataType.WEIGHT,
            unit: HealthDataUnit.KILOGRAM,
            dateFrom: at,
            dateTo: at,
            sourcePlatform: HealthPlatformType.appleHealth,
            sourceDeviceId: 'scale',
            sourceId: 'scale',
            sourceName: 'Scale',
          ),
    ];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final now = DateTime(2026, 8, 13, 12);
  late AppDatabase db;
  late _WeightsAdapter adapter;

  setUp(() async {
    db = await openTestDatabase();
    adapter = _WeightsAdapter()
      ..weights = [
        (DateTime(2026, 8, 12, 7), 81.0),
        (DateTime(2026, 8, 13, 7), 80.6),
      ];
  });

  tearDown(() => db.close());

  Future<ProviderContainer> container({bool onboarded = true}) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    if (onboarded) {
      await LocalProfileRepository(prefs).save(
        const Profile(
          goal: FitnessGoal.maintenance,
          activityLevel: ActivityLevel.active,
          weightKg: 85,
        ),
      );
    }
    final c = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        appDatabaseProvider.overrideWithValue(db),
        healthServiceProvider.overrideWithValue(
          HealthService(db, _FixedClock(now), health: adapter),
        ),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  /// A weigh-in the user typed in, before anything else runs.
  Future<void> typed(String dateIso, double kg) => db
      .into(db.bodyMeasurements)
      .insert(
        BodyMeasurementsCompanion.insert(
          dateIso: dateIso,
          metric: 'bodyweight',
          value: kg,
        ),
      );

  Future<Map<String, double>> logged() async => {
    for (final row in await db.select(db.bodyMeasurements).get())
      if (row.deletedAt == null) row.dateIso: row.value,
  };

  test('imports the days without a weigh-in and keeps the typed one', () async {
    await typed('2026-08-12', 82);
    final c = await container();

    expect(await c.read(healthWeightSyncProvider)(), 1);

    expect(await logged(), {'2026-08-12': 82.0, '2026-08-13': 80.6});
    expect(
      c.read(localProfileRepositoryProvider).currentProfile?.weightKg,
      80.6,
    );
    expect(await c.read(healthWeightSyncProvider)(), 0);
  });

  test('a weigh-in the user deleted does not come back', () async {
    await typed('2026-08-12', 82);
    final c = await container();
    await c.read(healthWeightSyncProvider)();
    final today = (await db.select(db.bodyMeasurements).get()).singleWhere(
      (row) => row.dateIso == '2026-08-13',
    );
    await c.read(measurementsRepositoryProvider).deleteMeasurement(today.id);

    expect(await c.read(healthWeightSyncProvider)(), 0);
    expect(await logged(), {'2026-08-12': 82.0});
  });

  // Health can be connected during onboarding. An import must not create the
  // profile that would end it.
  test('nothing is imported before there is a profile', () async {
    final c = await container(onboarded: false);

    expect(await c.read(healthWeightSyncProvider)(), 0);
    expect(await logged(), isEmpty);
    expect(c.read(localProfileRepositoryProvider).currentProfile, isNull);
  });

  test('a failed health read imports nothing and does not throw', () async {
    await typed('2026-08-12', 82);
    adapter.error = Exception('permission denied');
    final c = await container();

    expect(await c.read(healthWeightSyncProvider)(), 0);
    expect(await logged(), {'2026-08-12': 82.0});
  });
}
