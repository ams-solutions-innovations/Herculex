import 'package:flutter_test/flutter_test.dart';
import 'package:health/health.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/health/data/health_adapter.dart';
import 'package:herculex/features/health/data/health_service.dart';

import '../../support/fake_clock.dart';
import '../../support/test_database.dart';

/// The plugin on an iPhone: it has no sleep *session* type, and one type it
/// does not have fails the whole multi-type read.
class _IPhoneHealth extends Fake implements Health {
  _IPhoneHealth(this.points);

  final List<HealthDataPoint> points;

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
    return points.where((p) => types.contains(p.type)).toList();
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
}
