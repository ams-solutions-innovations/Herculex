import 'package:health/health.dart';

abstract class HealthAdapter {
  Future<void> configure();

  Future<bool?> hasPermissions(
    List<HealthDataType> types, {
    List<HealthDataAccess>? permissions,
  });

  Future<bool> requestAuthorization(
    List<HealthDataType> types, {
    List<HealthDataAccess>? permissions,
  });

  Future<int?> getTotalStepsInInterval(DateTime startTime, DateTime endTime);

  Future<List<HealthDataPoint>> getHealthDataFromTypes({
    required List<HealthDataType> types,
    required DateTime startTime,
    required DateTime endTime,
  });

  Future<bool> writeHealthData({
    required num value,
    required HealthDataType type,
    required DateTime startTime,
    required DateTime endTime,
  });

  Future<bool> writeWorkoutData({
    required HealthWorkoutActivityType activityType,
    required String title,
    required DateTime start,
    required DateTime end,
    required int totalEnergyBurned,
    required HealthDataUnit totalEnergyBurnedUnit,
  });
}

/// A store that can say whether this phone records a type at all. A store
/// that cannot say is taken to have every type its platform has.
abstract interface class HealthTypeAvailability {
  Future<bool> isAvailableOnDevice(HealthDataType type);
}

/// Health Connect's separate permission to read data from before the 30 days
/// preceding the first grant. HealthKit has no such limit.
abstract interface class HealthHistoryAccess {
  /// Whether this Health Connect offers the permission at all.
  Future<bool> isHistoryAvailable();
  Future<bool> isHistoryAuthorized();
  Future<bool> requestHistoryAuthorization();
}

/// For platforms with no health store (the web): never authorized, reads
/// nothing, writes nothing. Health samples are device-only and never synced,
/// so there is nothing to fall back to.
class UnavailableHealthAdapter implements HealthAdapter {
  const UnavailableHealthAdapter();

  @override
  Future<void> configure() async {}

  @override
  Future<bool?> hasPermissions(
    List<HealthDataType> types, {
    List<HealthDataAccess>? permissions,
  }) async => false;

  @override
  Future<bool> requestAuthorization(
    List<HealthDataType> types, {
    List<HealthDataAccess>? permissions,
  }) async => false;

  @override
  Future<int?> getTotalStepsInInterval(
    DateTime startTime,
    DateTime endTime,
  ) async => null;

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

class PluginHealthAdapter
    implements HealthAdapter, HealthTypeAvailability, HealthHistoryAccess {
  PluginHealthAdapter({Health? health}) : _health = health ?? Health();

  final Health _health;

  @override
  Future<bool> isHistoryAvailable() => _health.isHealthDataHistoryAvailable();

  @override
  Future<bool> isHistoryAuthorized() => _health.isHealthDataHistoryAuthorized();

  @override
  Future<bool> requestHistoryAuthorization() =>
      _health.requestHealthDataHistoryAuthorization();

  /// Health Connect has skin temperature only on phones that support it, and
  /// the plugin fails any read that includes it elsewhere.
  @override
  Future<bool> isAvailableOnDevice(HealthDataType type) async {
    if (!_health.isDataTypeAvailable(type)) return false;
    if (type == HealthDataType.SKIN_TEMPERATURE) {
      return _health.isSkinTemperatureAvailable();
    }
    return true;
  }

  @override
  Future<void> configure() async {
    try {
      await _health.configure();
    } catch (_) {
      // Ignore configure errors on non-supported platforms
    }
  }

  @override
  Future<bool?> hasPermissions(
    List<HealthDataType> types, {
    List<HealthDataAccess>? permissions,
  }) {
    return _health.hasPermissions(types, permissions: permissions);
  }

  @override
  Future<bool> requestAuthorization(
    List<HealthDataType> types, {
    List<HealthDataAccess>? permissions,
  }) {
    return _health.requestAuthorization(types, permissions: permissions);
  }

  @override
  Future<int?> getTotalStepsInInterval(DateTime startTime, DateTime endTime) {
    return _health.getTotalStepsInInterval(startTime, endTime);
  }

  @override
  Future<List<HealthDataPoint>> getHealthDataFromTypes({
    required List<HealthDataType> types,
    required DateTime startTime,
    required DateTime endTime,
  }) async {
    // The plugin fails the whole read over one type the platform lacks
    // (iOS has no SLEEP_SESSION), so only ask for the ones it has.
    final available = types.where(_health.isDataTypeAvailable).toList();
    if (available.isEmpty) return const [];
    return _health.getHealthDataFromTypes(
      types: available,
      startTime: startTime,
      endTime: endTime,
    );
  }

  @override
  Future<bool> writeHealthData({
    required num value,
    required HealthDataType type,
    required DateTime startTime,
    required DateTime endTime,
  }) {
    return _health.writeHealthData(
      value: value.toDouble(),
      type: type,
      startTime: startTime,
      endTime: endTime,
    );
  }

  @override
  Future<bool> writeWorkoutData({
    required HealthWorkoutActivityType activityType,
    required String title,
    required DateTime start,
    required DateTime end,
    required int totalEnergyBurned,
    required HealthDataUnit totalEnergyBurnedUnit,
  }) {
    return _health.writeWorkoutData(
      activityType: activityType,
      title: title,
      start: start,
      end: end,
      totalEnergyBurned: totalEnergyBurned,
      totalEnergyBurnedUnit: totalEnergyBurnedUnit,
    );
  }
}
