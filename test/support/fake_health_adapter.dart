import 'package:health/health.dart';
import 'package:herculex/features/health/data/health_adapter.dart';

/// A health store holding workouts only, answering the way HealthKit does:
/// it never says whether read access was granted.
class FakeHealthAdapter implements HealthAdapter {
  FakeHealthAdapter([this.workouts = const []]);

  List<HealthDataPoint> workouts;

  /// What the system prompt answers.
  bool authorize = true;
  int authorizationRequests = 0;
  DateTime? lastReadFrom;

  @override
  Future<void> configure() async {}

  @override
  Future<bool?> hasPermissions(
    List<HealthDataType> types, {
    List<HealthDataAccess>? permissions,
  }) async => null;

  @override
  Future<bool> requestAuthorization(
    List<HealthDataType> types, {
    List<HealthDataAccess>? permissions,
  }) async {
    authorizationRequests++;
    return authorize;
  }

  @override
  Future<List<HealthDataPoint>> getHealthDataFromTypes({
    required List<HealthDataType> types,
    required DateTime startTime,
    required DateTime endTime,
  }) async {
    lastReadFrom = startTime;
    return types.contains(HealthDataType.WORKOUT) ? workouts : const [];
  }

  @override
  Future<int?> getTotalStepsInInterval(
    DateTime startTime,
    DateTime endTime,
  ) async => null;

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

/// A workout as the health plugin returns it.
HealthDataPoint workoutPoint(
  String id, {
  required DateTime start,
  Duration length = const Duration(minutes: 40),
  HealthWorkoutActivityType activity = HealthWorkoutActivityType.RUNNING,
  int? kcal = 410,
  String sourceId = 'com.strava.stravaride',
  String sourceName = 'Strava',
}) => HealthDataPoint(
  uuid: id,
  value: WorkoutHealthValue(
    workoutActivityType: activity,
    totalEnergyBurned: kcal,
  ),
  type: HealthDataType.WORKOUT,
  unit: HealthDataUnit.NO_UNIT,
  dateFrom: start,
  dateTo: start.add(length),
  sourcePlatform: HealthPlatformType.appleHealth,
  sourceDeviceId: 'device',
  sourceId: sourceId,
  sourceName: sourceName,
);
