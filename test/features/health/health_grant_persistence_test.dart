import 'package:flutter_test/flutter_test.dart';
import 'package:health/health.dart';
import 'package:herculex/features/health/data/health_adapter.dart';
import 'package:herculex/features/health/data/health_grant_store.dart';
import 'package:herculex/features/health/data/health_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
import '../../support/test_database.dart';

/// HealthKit never says whether read access was granted: `hasPermissions`
/// answers null. Health Connect answers true or false.
class _Adapter implements HealthAdapter {
  _Adapter(this.answer);
  bool? answer;
  bool grantOnRequest = true;

  @override
  Future<void> configure() async {}

  @override
  Future<bool?> hasPermissions(
    List<HealthDataType> types, {
    List<HealthDataAccess>? permissions,
  }) async => answer;

  @override
  Future<bool> requestAuthorization(
    List<HealthDataType> types, {
    List<HealthDataAccess>? permissions,
  }) async => grantOnRequest;

  @override
  Future<int?> getTotalStepsInInterval(DateTime s, DateTime e) async => null;

  @override
  Future<List<HealthDataPoint>> getHealthDataFromTypes({
    required List<HealthDataType> types,
    required DateTime startTime,
    required DateTime endTime,
  }) async => const [];

  @override
  Future<bool> writeHealthData({
    required num value,
    required HealthDataType type,
    required DateTime startTime,
    required DateTime endTime,
  }) async => false;

  @override
  Future<bool> writeWorkoutData({
    required HealthWorkoutActivityType activityType,
    required String title,
    required DateTime start,
    required DateTime end,
    required int totalEnergyBurned,
    required HealthDataUnit totalEnergyBurnedUnit,
  }) async => false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<HealthService> launch(_Adapter adapter) async {
    final prefs = await SharedPreferences.getInstance();
    return HealthService(
      await openTestDatabase(),
      FakeClock(DateTime(2026, 12, 2, 22)),
      health: adapter,
      grants: HealthGrantStore(prefs),
    );
  }

  setUp(() => SharedPreferences.setMockInitialValues({}));

  // Regression 2026-12-02: Apple Health showed "Not connected" on every
  // launch and auto-sync never ran on iPhone, because HealthKit's null was
  // read as "not granted".
  test('stays connected across launches when HealthKit will not say', () async {
    final first = await launch(_Adapter(null));
    expect(await first.checkHasPermissions(), isFalse, reason: 'never asked');

    expect(await first.requestPermissions('apple'), isTrue);

    final relaunched = await launch(_Adapter(null));
    expect(await relaunched.checkHasPermissions(), isTrue);
  });

  test('switching it off is remembered too', () async {
    final service = await launch(_Adapter(null));
    await service.requestPermissions('apple');
    await service.forgetGrant();

    final relaunched = await launch(_Adapter(null));
    expect(await relaunched.checkHasPermissions(), isFalse);
  });

  test('a refused request is not remembered as a grant', () async {
    final adapter = _Adapter(null)..grantOnRequest = false;
    final service = await launch(adapter);
    expect(await service.requestPermissions('apple'), isFalse);
    expect(await (await launch(_Adapter(null))).checkHasPermissions(), isFalse);
  });

  test(
    'a definite answer from the OS wins over the remembered grant',
    () async {
      final service = await launch(_Adapter(null));
      await service.requestPermissions('google');

      // Revoked in Health Connect since: Android reports it.
      expect(
        await (await launch(_Adapter(false))).checkHasPermissions(),
        isFalse,
      );
    },
  );
}
