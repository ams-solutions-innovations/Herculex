import 'package:flutter_test/flutter_test.dart';
import 'package:health/health.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/health/data/health_grant_store.dart';
import 'package:herculex/features/health/data/health_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
import '../../support/fake_health_adapter.dart';
import '../../support/test_database.dart';

HealthDataPoint _weighIn(double kg, String sourceId) => HealthDataPoint(
  uuid: '$sourceId-$kg',
  value: NumericHealthValue(numericValue: kg),
  type: HealthDataType.WEIGHT,
  unit: HealthDataUnit.KILOGRAM,
  dateFrom: DateTime(2026, 12, 7, 7),
  dateTo: DateTime(2026, 12, 7, 7),
  sourcePlatform: HealthPlatformType.appleHealth,
  sourceDeviceId: 'phone',
  sourceId: sourceId,
  sourceName: sourceId,
);

/// What the plugin reports on Android: Health Connect has no source id, the
/// writing app's package name is the source *name*.
HealthDataPoint _androidWeighIn(double kg, String packageName) =>
    HealthDataPoint(
      uuid: '$packageName-$kg',
      value: NumericHealthValue(numericValue: kg),
      type: HealthDataType.WEIGHT,
      unit: HealthDataUnit.KILOGRAM,
      dateFrom: DateTime(2026, 12, 7, 7),
      dateTo: DateTime(2026, 12, 7, 7),
      sourcePlatform: HealthPlatformType.googleHealthConnect,
      sourceDeviceId: 'phone',
      sourceId: '',
      sourceName: packageName,
    );

void main() {
  final at = DateTime(2026, 12, 7, 8, 30);
  late AppDatabase db;
  late FakeHealthAdapter health;
  late SharedPreferences prefs;

  setUp(() async {
    db = await openTestDatabase();
    health = FakeHealthAdapter();
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });
  tearDown(() => db.close());

  Future<HealthService> service({bool connected = true}) async {
    final grants = HealthGrantStore(prefs);
    if (connected) await grants.remember(true);
    return HealthService(db, FakeClock(at), health: health, grants: grants);
  }

  test('writes the weight in kg when the account connected Health', () async {
    expect(
      await (await service()).writeWeightToHealth(kg: 82.4, at: at),
      isTrue,
    );
    expect(health.writes, [(type: HealthDataType.WEIGHT, value: 82.4, at: at)]);
  });

  test("does nothing without the account's own grant", () async {
    final s = await service(connected: false);
    expect(await s.writeWeightToHealth(kg: 82.4, at: at), isFalse);
    expect(health.writes, isEmpty);
    expect(health.authorizationRequests, 0);
  });

  test('asks for write access once when only read was granted', () async {
    health.writeAuthorized = false;
    final s = await service();
    expect(await s.writeWeightToHealth(kg: 82.4, at: at), isTrue);
    expect(await s.writeWeightToHealth(kg: 82.0, at: at), isTrue);
    expect(health.authorizationRequests, 1);
    expect(health.writes, hasLength(2));
  });

  test('a refused write permission returns false and does not throw', () async {
    health
      ..writeAuthorized = false
      ..authorize = false;
    final s = await service();
    expect(await s.writeWeightToHealth(kg: 82.4, at: at), isFalse);
    expect(health.writes, isEmpty);
  });

  test('a failing store returns false and does not throw', () async {
    health.writeError = HealthException(HealthDataType.WEIGHT, 'boom');
    final s = await service();
    expect(await s.writeWeightToHealth(kg: 82.4, at: at), isFalse);
  });

  test('checkHasPermissions does not demand weight write access', () async {
    // Health Connect, connected before weight writing existed: read
    // granted, write not.
    health
      ..definiteAnswers = true
      ..writeAuthorized = false;
    expect(await (await service()).checkHasPermissions(), isTrue);
  });

  test('connecting asks for weight write access too', () async {
    health.writeAuthorized = false;
    await (await service(connected: false)).requestPermissions('apple');
    expect(health.writeAuthorized, isTrue);
  });

  test('readWeightSamples skips samples Herculex wrote itself', () async {
    health.weights = [
      _weighIn(82.4, herculexHealthSourceId),
      _weighIn(81.9, 'com.withings.wiScaleNG'),
    ];
    final read = await (await service()).readWeightSamples();
    expect(read.value?.map((s) => s.kg), [81.9]);
  });

  test('on Android too, Herculex\'s own weigh-ins are skipped', () async {
    health.weights = [
      _androidWeighIn(82.4, herculexHealthSourceId),
      _androidWeighIn(81.9, 'com.withings.wiscale2'),
    ];
    final read = await (await service()).readWeightSamples();
    expect(read.value?.map((s) => s.kg), [81.9]);
  });
}
