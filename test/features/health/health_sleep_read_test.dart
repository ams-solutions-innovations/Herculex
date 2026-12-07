import 'package:flutter_test/flutter_test.dart';
import 'package:health/health.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/health/data/health_adapter.dart';
import 'package:herculex/features/health/data/health_service.dart';

import 'package:herculex/features/sleep/data/sleep_repository.dart';

import '../../support/fake_clock.dart';
import '../../support/test_database.dart';

/// The plugin on an iPhone: it has no sleep *session* type, and one type it
/// does not have fails the whole multi-type read.
class _IPhoneHealth extends Fake implements Health {
  _IPhoneHealth(this.points);

  final List<HealthDataPoint> points;

  /// Start of every read that asked for a sleep type.
  final List<DateTime> sleepReadsFrom = [];

  /// Reads starting before this fail, as a store sometimes does.
  DateTime? failReadsBefore;

  @override
  Future<void> configure() async {}

  @override
  bool isDataTypeAvailable(HealthDataType dataType) =>
      dataType != HealthDataType.SLEEP_SESSION;

  @override
  Future<List<HealthDataPoint>> getHealthDataFromTypes({
    required List<HealthDataType> types,
    Map<HealthDataType, HealthDataUnit>? preferredUnits,
    required DateTime startTime,
    required DateTime endTime,
    List<RecordingMethod> recordingMethodsToFilter = const [],
  }) async {
    for (final type in types) {
      if (!isDataTypeAvailable(type)) {
        throw HealthException(type, 'Not available on platform appleHealth');
      }
    }
    if (types.contains(HealthDataType.SLEEP_ASLEEP)) {
      sleepReadsFrom.add(startTime);
    }
    if (failReadsBefore case final limit? when startTime.isBefore(limit)) {
      throw HealthException(types.first, 'store unavailable');
    }
    return points
        .where(
          (p) =>
              types.contains(p.type) &&
              p.dateTo.isAfter(startTime) &&
              p.dateFrom.isBefore(endTime),
        )
        .toList();
  }

  @override
  Future<int?> getTotalStepsInInterval(
    DateTime startTime,
    DateTime endTime, {
    bool includeManualEntry = true,
  }) async => null;
}

HealthDataPoint _stage(HealthDataType type, DateTime from, DateTime to) =>
    HealthDataPoint(
      uuid: '${type.name}-${from.toIso8601String()}',
      value: NumericHealthValue(numericValue: to.difference(from).inMinutes),
      type: type,
      unit: HealthDataUnit.MINUTE,
      dateFrom: from,
      dateTo: to,
      sourcePlatform: HealthPlatformType.appleHealth,
      sourceDeviceId: 'watch',
      sourceId: 'com.apple.health',
      sourceName: 'Apple Watch',
    );

void main() {
  late AppDatabase db;

  setUp(() async => db = await openTestDatabase());
  tearDown(() => db.close());

  test('reads a night an Apple Watch recorded on an iPhone', () async {
    // Core ("light") sleep is most of what a watch records.
    final night = [
      _stage(
        HealthDataType.SLEEP_LIGHT,
        DateTime(2026, 12, 6, 23),
        DateTime(2026, 12, 7, 2),
      ),
      _stage(
        HealthDataType.SLEEP_DEEP,
        DateTime(2026, 12, 7, 2),
        DateTime(2026, 12, 7, 3),
      ),
      _stage(
        HealthDataType.SLEEP_AWAKE,
        DateTime(2026, 12, 7, 3),
        DateTime(2026, 12, 7, 3, 30),
      ),
      _stage(
        HealthDataType.SLEEP_REM,
        DateTime(2026, 12, 7, 3, 30),
        DateTime(2026, 12, 7, 5),
      ),
    ];
    final service = HealthService(
      db,
      FakeClock(DateTime(2026, 12, 7, 12)),
      health: PluginHealthAdapter(health: _IPhoneHealth(night)),
    );

    final read = await service.runDailySync();

    expect(read.sleepHours.isAvailable, isTrue, reason: '${read.sleepHours}');
    expect(read.sleepHours.value, 5.5, reason: 'awake time is not sleep');
    final stored = await db.select(db.healthSamples).get();
    expect(stored.where((s) => s.kind == 'sleep_hours').map((s) => s.value), [
      5.5,
    ]);
  });

  group('past nights', () {
    final clock = FakeClock(DateTime(2026, 12, 7, 12));
    late _IPhoneHealth health;
    late HealthService service;

    // Core sleep 23:00–07:00 ending on Dec 4, 5, 6 and 7.
    List<HealthDataPoint> fourNights() => [
      for (var day = 4; day <= 7; day++)
        _stage(
          HealthDataType.SLEEP_LIGHT,
          DateTime(2026, 12, day - 1, 23),
          DateTime(2026, 12, day, 7),
        ),
    ];

    Future<Map<String, double>> sleepRows() async => {
      for (final s in await db.select(db.healthSamples).get())
        if (s.kind == 'sleep_hours') s.dateIso: s.value,
    };

    setUp(() {
      health = _IPhoneHealth(fourNights());
      service = HealthService(
        db,
        clock,
        health: PluginHealthAdapter(health: health),
      );
    });

    test('past nights are imported, not only last night', () async {
      await service.runDailySync();
      expect(await sleepRows(), {
        '2026-12-04': 8.0,
        '2026-12-05': 8.0,
        '2026-12-06': 8.0,
        '2026-12-07': 8.0,
      });
    });

    test('a night entered by hand is not overwritten', () async {
      await SleepRepository(
        db,
        clock,
      ).saveManualSleep(dateIso: '2026-12-05', totalHours: 6.0);
      await service.runDailySync();
      expect((await sleepRows())['2026-12-05'], 6.0);
    });

    test('the 30-night read runs once a day', () async {
      await service.runDailySync();
      await service.runDailySync();
      expect(
        health.sleepReadsFrom.where((d) => d.isBefore(DateTime(2026, 12, 6))),
        hasLength(1),
      );
    });

    test('a failing backfill does not fail the daily sync', () async {
      health.failReadsBefore = DateTime(2026, 12, 6);
      final read = await service.runDailySync();
      expect(read.sleepHours.isAvailable, isTrue);
      expect(await sleepRows(), {'2026-12-07': 8.0});
    });
  });
}
