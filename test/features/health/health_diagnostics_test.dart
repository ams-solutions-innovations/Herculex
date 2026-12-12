import 'package:flutter_test/flutter_test.dart';
import 'package:health/health.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/health/data/health_service.dart';

import '../../support/fake_health_adapter.dart';
import '../../support/test_database.dart';

class _FixedClock implements Clock {
  const _FixedClock(this.fixed);
  final DateTime fixed;

  @override
  DateTime now() => fixed;
}

/// The rule check screen prints what the phone's health store really holds for
/// resting heart rate, so a wrong number on the sleep gauge can be traced.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime(2026, 12, 12, 8);
  late AppDatabase db;
  late FakeHealthAdapter adapter;
  late HealthService service;

  setUp(() async {
    db = await openTestDatabase();
    adapter = FakeHealthAdapter();
    service = HealthService(db, _FixedClock(now), health: adapter);
  });

  tearDown(() => db.close());

  HealthDataPoint resting(double bpm, DateTime at) => HealthDataPoint(
    uuid: 'r-$bpm',
    value: NumericHealthValue(numericValue: bpm),
    type: HealthDataType.RESTING_HEART_RATE,
    unit: HealthDataUnit.BEATS_PER_MINUTE,
    dateFrom: at,
    dateTo: at,
    sourcePlatform: HealthPlatformType.appleHealth,
    sourceDeviceId: 'device',
    sourceId: 'com.apple.health',
    sourceName: 'Watch',
  );

  test('every resting heart rate sample is listed with its source', () async {
    adapter.points = {
      HealthDataType.RESTING_HEART_RATE: [
        resting(52, DateTime(2026, 12, 12, 7)),
        resting(61, DateTime(2026, 12, 11, 7)),
      ],
    };

    final lines = await service.describeRestingHeartRate();

    expect(lines.join('\n'), contains('2 resting heart rate samples'));
    expect(lines.join('\n'), contains('52 bpm (Watch)'));
    expect(lines.join('\n'), contains('61 bpm (Watch)'));
  });

  test('a failed read says so instead of throwing', () async {
    adapter.readErrors = {
      HealthDataType.RESTING_HEART_RATE: StateError('no access'),
    };

    final lines = await service.describeRestingHeartRate();

    expect(lines.single, contains('read failed'));
  });
}
