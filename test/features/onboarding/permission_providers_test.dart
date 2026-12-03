import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health/health.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/features/health/application/health_providers.dart';
import 'package:herculex/features/health/data/health_adapter.dart';
import 'package:herculex/features/health/data/health_grant_store.dart';
import 'package:herculex/features/health/data/health_service.dart';
import 'package:herculex/features/onboarding/application/permission_providers.dart';
import 'package:herculex/services/platform/app_permissions.dart';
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

  Future<ProviderContainer> container(_Adapter adapter) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final service = HealthService(
      await openTestDatabase(),
      FakeClock(DateTime(2026, 12, 2, 22)),
      health: adapter,
      grants: HealthGrantStore(prefs),
    );
    final c = ProviderContainer(
      overrides: [
        platformCapabilitiesProvider.overrideWithValue(
          const PlatformCapabilities(
            isWeb: false,
            platform: TargetPlatform.iOS,
          ),
        ),
        healthServiceProvider.overrideWithValue(service),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  test('allowing health connects it and reads today straight away', () async {
    final c = await container(_Adapter(null));

    expect(
      await c.read(appPermissionsProvider).request(AppPermission.health),
      isTrue,
    );
    await pumpEventQueue(times: 100);

    expect(c.read(healthPermissionStatusProvider)['apple'], isTrue);
    expect(c.read(lastDailyHealthReadProvider), isNotNull);
    expect(c.read(lastHealthSyncTimestampProvider), isNotNull);
  });

  test('a refusal leaves health disconnected and reads nothing', () async {
    final c = await container(_Adapter(null)..grantOnRequest = false);

    expect(
      await c.read(appPermissionsProvider).request(AppPermission.health),
      isFalse,
    );
    await pumpEventQueue(times: 100);

    expect(c.read(healthPermissionStatusProvider)['apple'], isFalse);
    expect(c.read(lastDailyHealthReadProvider), isNull);
  });
}
