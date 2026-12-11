import 'dart:async';

import 'package:health/health.dart';
import 'package:herculex/features/health/data/health_adapter.dart';

/// A health store holding workouts, weigh-ins and whatever is put in
/// [points], answering the way HealthKit does: it never says whether read
/// access was granted.
class FakeHealthAdapter
    implements HealthAdapter, HealthTypeAvailability, HealthHistoryAccess {
  FakeHealthAdapter([this.workouts = const []]);

  List<HealthDataPoint> workouts;

  /// Served for reads of any other type, within the time asked for.
  Map<HealthDataType, List<HealthDataPoint>> points = {};

  /// Thrown by a read that asks for the type.
  Map<HealthDataType, Object> readErrors = {};

  /// A read of [points] this says yes to waits for [releaseReads].
  bool Function(List<HealthDataType> types, DateTime from)? holdReads;
  final Completer<void> releaseReads = Completer<void>();

  /// Called as a read of [points] starts, before it is answered.
  void Function(List<HealthDataType> types, DateTime from)? duringRead;

  /// Whether Herculex is on screen. Health Connect refuses a read from an app
  /// in the background, and the plugin answers it with no readings.
  bool inForeground = true;

  /// Types this phone cannot record (skin temperature on many Android phones).
  Set<HealthDataType> unavailableTypes = {};

  /// With [definiteAnswers], a READ-only check is granted only for these.
  /// Null: every READ-only check is granted.
  Set<HealthDataType>? grantedReads;

  /// What the user ticks when [requestAuthorization] shows the prompt and
  /// [authorize] is true; null: everything asked for. Added to [grantedReads].
  Set<HealthDataType>? grantOnRequest;

  /// Health Connect's permission to read past 30 days.
  bool historyAvailable = false;
  bool historyAuthorized = false;
  bool authorizeHistory = true;
  int historyRequests = 0;

  /// Every [hasPermissions] and [requestAuthorization] call, in order.
  final List<({List<HealthDataType> types, List<HealthDataAccess>? access})>
  permissionChecks = [];
  final List<({List<HealthDataType> types, List<HealthDataAccess>? access})>
  authorizationRequestCalls = [];

  /// Every read of [points], with the types and the time asked for.
  final List<({List<HealthDataType> types, DateTime from, DateTime to})>
  pointReads = [];

  /// What the system prompt answers.
  bool authorize = true;
  int authorizationRequests = 0;
  DateTime? lastReadFrom;

  /// Whether the store already lets Herculex write body weight.
  bool writeAuthorized = true;

  /// Health Connect: every permission check gets a definite answer, false
  /// when it includes a weight write not yet granted. Otherwise HealthKit
  /// (plugin 13.3.1): only WRITE checks are answered; anything that includes
  /// reading, READ_WRITE too, gets null.
  bool definiteAnswers = false;

  /// Everything written with [writeHealthData].
  final List<({HealthDataType type, num value, DateTime at})> writes = [];

  /// Thrown by [writeHealthData] when set.
  Object? writeError;

  /// Weigh-ins in the store, returned for WEIGHT reads.
  List<HealthDataPoint> weights = const [];

  static bool _asksWeightWrite(
    List<HealthDataType> types,
    List<HealthDataAccess>? permissions,
  ) => [
    for (var i = 0; i < types.length; i++)
      if (types[i] == HealthDataType.WEIGHT &&
          permissions?.elementAtOrNull(i) != HealthDataAccess.READ)
        i,
  ].isNotEmpty;

  @override
  Future<void> configure() async {}

  @override
  Future<bool> isAvailableOnDevice(HealthDataType type) async =>
      !unavailableTypes.contains(type);

  @override
  Future<bool?> hasPermissions(
    List<HealthDataType> types, {
    List<HealthDataAccess>? permissions,
  }) async {
    permissionChecks.add((types: types, access: permissions));
    final asksWrite = _asksWeightWrite(types, permissions);
    final readOnly =
        permissions == null ||
        permissions.every((p) => p == HealthDataAccess.READ);
    if (definiteAnswers && readOnly && grantedReads != null) {
      return types.every(grantedReads!.contains);
    }
    if (definiteAnswers) return !asksWrite || writeAuthorized;
    final writeOnly =
        permissions != null &&
        permissions.every((p) => p == HealthDataAccess.WRITE);
    return asksWrite && writeOnly ? writeAuthorized : null;
  }

  @override
  Future<bool> requestAuthorization(
    List<HealthDataType> types, {
    List<HealthDataAccess>? permissions,
  }) async {
    authorizationRequests++;
    authorizationRequestCalls.add((types: types, access: permissions));
    if (authorize && _asksWeightWrite(types, permissions)) {
      writeAuthorized = true;
    }
    if (authorize && grantedReads != null) {
      grantedReads = {...grantedReads!, ...(grantOnRequest ?? types)};
    }
    return authorize;
  }

  @override
  Future<bool> isHistoryAvailable() async => historyAvailable;

  @override
  Future<bool> isHistoryAuthorized() async => historyAuthorized;

  @override
  Future<bool> requestHistoryAuthorization() async {
    historyRequests++;
    historyAuthorized = authorizeHistory;
    return authorizeHistory;
  }

  @override
  Future<List<HealthDataPoint>> getHealthDataFromTypes({
    required List<HealthDataType> types,
    required DateTime startTime,
    required DateTime endTime,
  }) async {
    lastReadFrom = startTime;
    if (types.contains(HealthDataType.WEIGHT)) return weights;
    if (types.contains(HealthDataType.WORKOUT)) return workouts;
    pointReads.add((types: types, from: startTime, to: endTime));
    if (holdReads?.call(types, startTime) ?? false) await releaseReads.future;
    duringRead?.call(types, startTime);
    if (!inForeground) return const [];
    for (final type in types) {
      if (readErrors[type] case final error?) throw error;
    }
    return [
      for (final type in types)
        for (final p in points[type] ?? const <HealthDataPoint>[])
          if (!p.dateTo.isBefore(startTime) && p.dateFrom.isBefore(endTime)) p,
    ];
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
  }) async {
    if (writeError case final error?) throw error;
    writes.add((type: type, value: value, at: startTime));
    return true;
  }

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
