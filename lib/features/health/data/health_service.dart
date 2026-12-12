import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:health/health.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/data/local/local_wipe_generation.dart';
import 'package:herculex/features/health/data/health_adapter.dart';
import 'package:herculex/features/health/data/health_grant_store.dart';
import 'package:herculex/features/health/data/health_sync_marks.dart';
import 'package:herculex/features/health/domain/health_read_state.dart';
import 'package:herculex/features/health/domain/health_weight_import.dart';
import 'package:herculex/features/health/domain/night_biometrics.dart';
import 'package:herculex/features/health/domain/sleep_night_detail.dart';
import 'package:herculex/features/health/domain/sleep_nights.dart';
import 'package:herculex/features/sleep/data/night_biometrics_store.dart';
import 'package:herculex/features/sleep/domain/sleep_kinds.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';
import 'package:herculex/features/workouts/domain/workout_energy_estimator.dart';

part 'health_service/_diagnostics.part.dart';
part 'health_service/_night_vitals.part.dart';
part 'health_service/_night_vitals_catch_up.part.dart';
part 'health_service/_sleep_nights.part.dart';
part 'health_service/_weight_write.part.dart';
part 'health_service/_weight_samples.part.dart';

class HealthService {
  final AppDatabase _db;
  final Clock _clock;
  final HealthAdapter _health;
  final HealthGrantStore _grants;
  final HealthGrantStore _nightVitalsGrants;
  final HealthSyncMarks _marks;

  /// Whether the app is on screen now. Health Connect refuses a read from an
  /// app in the background and the plugin answers it with no readings.
  final bool Function() _isAppInForeground;
  final Map<String, Future<bool>> _pendingWorkoutExports = {};
  DateTime? _lastSyncTime;
  DailyHealthRead? _lastDailyRead;

  /// The day past nights were last imported on (`yyyy-MM-dd`).
  String? _sleepBackfilledOn;
  Future<void>? _pastSleepImport;

  /// The vitals read reaching past the last few nights, run behind the sync.
  Future<void>? _nightVitalsCatchUp;

  /// The last nights' vitals read, until done (it can outlast the sync).
  Future<void>? _nightVitalsDaily;

  /// The day the 30-night vitals pass last ran (`yyyy-MM-dd`).
  String? _nightVitalsSweptOn;

  /// Completes when the past-nights import [runDailySync] started is done.
  Future<void> get pastSleepImport => _pastSleepImport ?? Future.value();

  Future<void> _importPastSleep(String todayIso) async {
    final generation = LocalWipeGeneration.current;
    try {
      final history = !_marks.sleepHistoryImported;
      await (history ? importSleepHistory() : backfillSleepNights());
      // Read for an account wiped since: the next one starts over.
      if (LocalWipeGeneration.changedSince(generation)) return;
      if (history) await _marks.markSleepHistoryImported();
      _sleepBackfilledOn = todayIso;
    } catch (error) {
      // Past nights are a bonus: today's read is already saved. Tried again
      // on the next sync.
      debugPrint('Past sleep import failed: $error');
    }
  }

  HealthService(
    this._db,
    this._clock, {
    HealthAdapter? health,
    HealthGrantStore grants = const HealthGrantStore.none(),
    HealthGrantStore nightVitalsGrants = const HealthGrantStore.none(),
    HealthSyncMarks marks = const HealthSyncMarks.none(),
    bool Function() isAppInForeground = _alwaysInForeground,
  }) : _health = health ?? PluginHealthAdapter(),
       _grants = grants,
       _nightVitalsGrants = nightVitalsGrants,
       _marks = marks,
       _isAppInForeground = isAppInForeground;

  static bool _alwaysInForeground() => true;

  DateTime? get lastSyncTime => _lastSyncTime;
  DailyHealthRead? get lastDailyRead => _lastDailyRead;

  /// Best-effort session telemetry, never a permission prompt. Missing, late,
  /// unsupported, or denied health data simply leaves the set-based estimate.
  Future<List<WorkoutHeartRate>> readWorkoutHeartRates(
    DateTime start,
    DateTime end,
  ) async {
    if (!end.isAfter(start)) return const [];
    try {
      final points = await (() async {
        await _health.configure();
        return _health.getHealthDataFromTypes(
          types: const [HealthDataType.HEART_RATE],
          startTime: start,
          endTime: end,
        );
      })().timeout(const Duration(seconds: 3));
      return [
        for (final point in points)
          if (point.type == HealthDataType.HEART_RATE &&
              point.value is NumericHealthValue)
            WorkoutHeartRate(
              point.dateFrom,
              (point.value as NumericHealthValue).numericValue.toDouble(),
            ),
      ];
    } catch (_) {
      return const [];
    }
  }

  static const List<HealthDataType> _syncTypes = [
    HealthDataType.STEPS,
    HealthDataType.ACTIVE_ENERGY_BURNED,
    HealthDataType.RESTING_HEART_RATE,
    HealthDataType.HEART_RATE,
    HealthDataType.SLEEP_SESSION,
    HealthDataType.SLEEP_ASLEEP,
    HealthDataType.SLEEP_LIGHT,
    HealthDataType.SLEEP_DEEP,
    HealthDataType.SLEEP_REM,
    HealthDataType.WATER,
    HealthDataType.NUTRITION,
    HealthDataType.WEIGHT,
    HealthDataType.WORKOUT,
    HealthDataType.MENSTRUATION_FLOW,
  ];

  // WATER, NUTRITION and WORKOUT are written by this app; WEIGHT too, asked
  // for separately (see [_connectPermissions]). Everything else is read-only
  // telemetry and should not request write access.
  static const Set<HealthDataType> _readWriteTypes = {
    HealthDataType.WATER,
    HealthDataType.NUTRITION,
    HealthDataType.WORKOUT,
  };

  static List<HealthDataAccess> get _syncPermissions => _syncTypes
      .map(
        (t) => _readWriteTypes.contains(t)
            ? HealthDataAccess.READ_WRITE
            : HealthDataAccess.READ,
      )
      .toList();

  /// What connecting asks for: [_syncPermissions], plus writing body weight
  /// (logged in Herculex, mirrored to Health). Checks stay on
  /// [_syncPermissions]: Health Connect answers "not granted" to a set with a
  /// permission someone who connected earlier never saw, which would stop
  /// their sync without a word.
  static List<HealthDataAccess> get _connectPermissions => [
    for (final type in _syncTypes)
      type == HealthDataType.WEIGHT || _readWriteTypes.contains(type)
          ? HealthDataAccess.READ_WRITE
          : HealthDataAccess.READ,
  ];

  /// Checks whether authorization has already been granted, without
  /// prompting. Used to reconcile UI "connected" state on app start.
  ///
  /// A definite answer from the OS wins (Health Connect gives one). HealthKit
  /// answers null for read access, by design, so there the grant the user
  /// gave in [requestPermissions] is remembered and used instead.
  Future<bool> checkHasPermissions() async {
    await _health.configure();
    try {
      final answer = await _health.hasPermissions(
        _syncTypes,
        permissions: _syncPermissions,
      );
      return answer ?? _grants.granted;
    } catch (_) {
      return _grants.granted;
    }
  }

  /// The user switched health sync off: stop treating it as granted.
  Future<void> forgetGrant() => _grants.remember(false);

  /// Requests authorizations required for Samsung Health / Health Connect / Apple Health.
  Future<bool> requestPermissions(String platform) async {
    await _health.configure();
    final types = _syncTypes;
    final permissions = _connectPermissions;

    bool hasPermissions = false;
    try {
      hasPermissions =
          await _health.hasPermissions(types, permissions: permissions) ??
          false;
      if (!hasPermissions) {
        hasPermissions = await _health.requestAuthorization(
          types,
          permissions: permissions,
        );
      }
    } catch (_) {
      try {
        hasPermissions = await _health.requestAuthorization(types);
      } catch (_) {
        return false;
      }
    }
    if (hasPermissions) await _grants.remember(true);
    return hasPermissions;
  }

  /// Runs full sync for steps, sleep, water, food, workouts, and biometrics.
  Future<DailyHealthRead> runDailySync() async {
    await _health.configure();
    final now = _clock.now();
    final todayStr = _formatDateIso(now);
    final midnight = DateTime(now.year, now.month, now.day);
    // Buffer query window by +15 min so rounded interval buckets from watches/wearables are captured
    final queryEnd = now.add(const Duration(minutes: 15));

    final tonight = await _readTonight(midnight, queryEnd);
    final result = DailyHealthRead(
      dateIso: todayStr,
      steps: await _readSteps(midnight, queryEnd),
      activeKcal: await _readSummedNumeric(
        types: [HealthDataType.ACTIVE_ENERGY_BURNED],
        startTime: midnight,
        endTime: queryEnd,
      ),
      restingHr: await _readAverageNumeric(
        types: [HealthDataType.RESTING_HEART_RATE],
        startTime: midnight,
        endTime: queryEnd,
      ),
      sleepHours: tonight.hours,
      waterMl: await _readWaterMl(midnight, queryEnd),
      foodKcal: await _readSummedNumeric(
        types: [HealthDataType.NUTRITION],
        startTime: midnight,
        endTime: queryEnd,
      ),
      weightKg: await _readLatestNumeric(
        types: [HealthDataType.WEIGHT],
        startTime: now.addDays(-7),
        endTime: queryEnd,
      ),
      readAt: now,
    );

    await _persistDailyRead(result, tonight.detail);
    _lastSyncTime = now;
    _lastDailyRead = result;
    if (_sleepBackfilledOn != todayStr) {
      // The first one reads years of history: callers (onboarding among them)
      // must not wait for it.
      _pastSleepImport ??= _importPastSleep(
        todayStr,
      ).whenComplete(() => _pastSleepImport = null);
    }
    await _syncNightVitals();
    return result;
  }

  Future<HealthRead<List<HealthDataPoint>>> readWorkouts(int days) async {
    final now = _clock.now();
    final startTime = now.addDays(-days);
    const types = [HealthDataType.WORKOUT];
    try {
      await _health.configure();
      final data = await _health.getHealthDataFromTypes(
        types: types,
        startTime: startTime,
        endTime: now,
      );
      if (data.isEmpty) {
        return HealthRead<List<HealthDataPoint>>.empty(
          readAt: now,
          dataTypes: _typeNames(types),
        );
      }
      return HealthRead<List<HealthDataPoint>>.available(
        value: data,
        readAt: now,
        dataTypes: _typeNames(types),
      );
    } catch (error) {
      return _failedRead<List<HealthDataPoint>>(error, types, now);
    }
  }

  /// Writes water intake from Herculex out to Samsung Health / Health Connect.
  Future<bool> writeWaterToHealth(double volumeMl, DateTime timestamp) async {
    try {
      final liters = volumeMl / 1000.0;
      return await _health.writeHealthData(
        value: liters,
        type: HealthDataType.WATER,
        startTime: timestamp,
        endTime: timestamp,
      );
    } catch (_) {
      return false;
    }
  }

  /// Writes meal calories & macros from Herculex out to Samsung Health / Health Connect.
  Future<bool> writeMealToHealth({
    required double calories,
    double? proteinG,
    double? carbsG,
    double? fatG,
    required DateTime timestamp,
  }) async {
    try {
      return await _health.writeHealthData(
        value: calories,
        type: HealthDataType.NUTRITION,
        startTime: timestamp,
        endTime: timestamp,
      );
    } catch (_) {
      return false;
    }
  }

  /// Writes workout session from Herculex out to Samsung Health / Health Connect.
  Future<bool> writeWorkoutToHealth({
    required String activityName,
    required DateTime startTime,
    required DateTime endTime,
    required int totalCaloriesBurned,
    int? workoutSessionId,
    HealthWorkoutActivityType activityType =
        HealthWorkoutActivityType.STRENGTH_TRAINING,
  }) {
    final key = workoutSessionId?.toString() ?? startTime.toIso8601String();
    return _pendingWorkoutExports.putIfAbsent(key, () {
      return _writeWorkoutWithOwnership(
        activityName: activityName,
        startTime: startTime,
        endTime: endTime,
        totalCaloriesBurned: totalCaloriesBurned,
        activityType: activityType,
        workoutSessionId: workoutSessionId,
      ).whenComplete(() {
        _pendingWorkoutExports.remove(key);
      });
    });
  }

  Future<bool> _writeWorkoutWithOwnership({
    required String activityName,
    required DateTime startTime,
    required DateTime endTime,
    required int totalCaloriesBurned,
    int? workoutSessionId,
    HealthWorkoutActivityType activityType =
        HealthWorkoutActivityType.STRENGTH_TRAINING,
  }) async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      final sessions =
          await (_db.select(_db.workoutSessions)..where(
                (t) => workoutSessionId == null
                    ? t.startedAt.equals(startTime)
                    : t.id.equals(workoutSessionId),
              ))
              .get();
      final entityId = sessions.firstOrNull?.sessionUuid;
      if (entityId != null) {
        final ownership = await _db.transaction(() async {
          await _db.customStatement(
            'INSERT OR IGNORE INTO watch_health_exports (entity_id, owner, status) VALUES (?, ?, ?)',
            [entityId, 'phone', 'pending'],
          );
          return (await _db
                  .customSelect(
                    'SELECT owner, status FROM watch_health_exports WHERE entity_id = ?',
                    variables: [Variable(entityId)],
                  )
                  .getSingle())
              .data;
        });
        if (ownership['owner'] == 'watch') {
          return ownership['status'] == 'saved';
        }
        if (ownership['status'] == 'saved') return true;
        final saved = await _writeWorkoutToHealth(
          activityName: activityName,
          startTime: startTime,
          endTime: endTime,
          totalCaloriesBurned: totalCaloriesBurned,
          activityType: activityType,
        );
        if (saved) {
          await _db.customStatement(
            "UPDATE watch_health_exports SET status = 'saved' WHERE entity_id = ? AND owner = 'phone'",
            [entityId],
          );
        }
        return saved;
      }
    }
    return _writeWorkoutToHealth(
      activityName: activityName,
      startTime: startTime,
      endTime: endTime,
      totalCaloriesBurned: totalCaloriesBurned,
      activityType: activityType,
    );
  }

  Future<bool> _writeWorkoutToHealth({
    required String activityName,
    required DateTime startTime,
    required DateTime endTime,
    required int totalCaloriesBurned,
    required HealthWorkoutActivityType activityType,
  }) async {
    try {
      await _health.configure();
      return await _health.writeWorkoutData(
        activityType: activityType,
        title: activityName,
        start: startTime,
        end: endTime,
        totalEnergyBurned: totalCaloriesBurned,
        totalEnergyBurnedUnit: HealthDataUnit.KILOCALORIE,
      );
    } catch (_) {
      try {
        final fallbackType =
            activityType == HealthWorkoutActivityType.STRENGTH_TRAINING
            ? HealthWorkoutActivityType.WEIGHTLIFTING
            : HealthWorkoutActivityType.STRENGTH_TRAINING;
        return await _health.writeWorkoutData(
          activityType: fallbackType,
          title: activityName,
          start: startTime,
          end: endTime,
          totalEnergyBurned: totalCaloriesBurned,
          totalEnergyBurnedUnit: HealthDataUnit.KILOCALORIE,
        );
      } catch (_) {
        return false;
      }
    }
  }

  Stream<List<HealthSampleData>> watchTodaySamples() {
    final todayStr = _formatDateIso(_clock.now());
    return (_db.select(
      _db.healthSamples,
    )..where((t) => t.dateIso.equals(todayStr))).watch();
  }

  Future<HealthRead<double>> getAverageSteps(int days) async {
    final now = _clock.now();
    final cutoff = now.addDays(-days);
    final samples =
        await (_db.select(_db.healthSamples)..where(
              (t) =>
                  t.kind.equals('steps') &
                  t.dateIso.isBiggerOrEqualValue(_formatDateIso(cutoff)),
            ))
            .get();

    if (samples.isEmpty) {
      return HealthRead<double>.empty(readAt: now, dataTypes: const ['steps']);
    }

    final sum = samples.fold<double>(
      0.0,
      (val, element) => val + element.value,
    );
    return HealthRead<double>.available(
      value: sum / samples.length,
      readAt: now,
      dataTypes: const ['steps'],
    );
  }

  Future<int> getDaysOfStepHistory() async {
    final samples =
        await (_db.selectOnly(_db.healthSamples, distinct: true)
              ..addColumns([_db.healthSamples.dateIso])
              ..where(_db.healthSamples.kind.equals('steps')))
            .get();
    return samples.length;
  }

  Future<HealthRead<double>> _readSteps(
    DateTime startTime,
    DateTime endTime,
  ) async {
    const types = [HealthDataType.STEPS];
    try {
      int? steps = await _health.getTotalStepsInInterval(startTime, endTime);

      // Query raw data points across all connected sources (Samsung Health, Galaxy Watch, Google Fit, phone pedometer)
      List<HealthDataPoint> data = [];
      try {
        data = await _health.getHealthDataFromTypes(
          types: types,
          startTime: startTime,
          endTime: endTime,
        );
      } catch (_) {
        // Fallback: If raw point retrieval fails, continue with aggregate value
      }

      double maxSourceSum = 0;
      if (data.isNotEmpty) {
        final Map<String, double> stepsBySource = {};
        for (final point in data) {
          final val = _numericValue(point);
          if (val != null && val > 0) {
            final sourceKey = point.sourceName.isNotEmpty
                ? point.sourceName
                : (point.sourceId.isNotEmpty ? point.sourceId : 'default');
            stepsBySource[sourceKey] = (stepsBySource[sourceKey] ?? 0.0) + val;
          }
        }

        for (final sum in stepsBySource.values) {
          if (sum > maxSourceSum) {
            maxSourceSum = sum;
          }
        }
      }

      final effectiveSteps = (steps != null && steps > maxSourceSum)
          ? steps.toDouble()
          : (maxSourceSum > 0 ? maxSourceSum : (steps?.toDouble()));

      if (effectiveSteps == null) {
        return HealthRead<double>.empty(
          readAt: endTime,
          dataTypes: _typeNames(types),
        );
      }
      return HealthRead<double>.available(
        value: effectiveSteps,
        readAt: endTime,
        dataTypes: _typeNames(types),
      );
    } catch (error) {
      return _failedRead<double>(error, types, endTime);
    }
  }

  Future<HealthRead<double>> _readSummedNumeric({
    required List<HealthDataType> types,
    required DateTime startTime,
    required DateTime endTime,
  }) async {
    try {
      final data = await _health.getHealthDataFromTypes(
        types: types,
        startTime: startTime,
        endTime: endTime,
      );
      final values = _numericValues(data);
      if (values.isEmpty) {
        return HealthRead<double>.empty(
          readAt: endTime,
          dataTypes: _typeNames(types),
        );
      }
      final sum = values.fold<double>(0.0, (value, next) => value + next);
      return HealthRead<double>.available(
        value: sum,
        readAt: endTime,
        dataTypes: _typeNames(types),
      );
    } catch (error) {
      return _failedRead<double>(error, types, endTime);
    }
  }

  Future<HealthRead<double>> _readAverageNumeric({
    required List<HealthDataType> types,
    required DateTime startTime,
    required DateTime endTime,
  }) async {
    try {
      final data = await _health.getHealthDataFromTypes(
        types: types,
        startTime: startTime,
        endTime: endTime,
      );
      final values = _numericValues(data);
      if (values.isEmpty) {
        return HealthRead<double>.empty(
          readAt: endTime,
          dataTypes: _typeNames(types),
        );
      }
      final sum = values.fold<double>(0.0, (value, next) => value + next);
      return HealthRead<double>.available(
        value: sum / values.length,
        readAt: endTime,
        dataTypes: _typeNames(types),
      );
    } catch (error) {
      return _failedRead<double>(error, types, endTime);
    }
  }

  Future<HealthRead<double>> _readLatestNumeric({
    required List<HealthDataType> types,
    required DateTime startTime,
    required DateTime endTime,
  }) async {
    try {
      final data = await _health.getHealthDataFromTypes(
        types: types,
        startTime: startTime,
        endTime: endTime,
      );
      final sorted = [...data]
        ..sort((a, b) => a.dateFrom.compareTo(b.dateFrom));
      for (final point in sorted.reversed) {
        final value = _numericValue(point);
        if (value != null) {
          return HealthRead<double>.available(
            value: value,
            readAt: endTime,
            dataTypes: _typeNames(types),
          );
        }
      }
      return HealthRead<double>.empty(
        readAt: endTime,
        dataTypes: _typeNames(types),
      );
    } catch (error) {
      return _failedRead<double>(error, types, endTime);
    }
  }

  Future<HealthRead<double>> _readWaterMl(
    DateTime startTime,
    DateTime endTime,
  ) async {
    const types = [HealthDataType.WATER];
    try {
      final data = await _health.getHealthDataFromTypes(
        types: types,
        startTime: startTime,
        endTime: endTime,
      );
      final values = _numericValues(data);
      if (values.isEmpty) {
        return HealthRead<double>.empty(
          readAt: endTime,
          dataTypes: _typeNames(types),
        );
      }
      final total = values.fold<double>(0.0, (sum, raw) {
        return sum + (raw < 10 ? raw * 1000.0 : raw);
      });
      return HealthRead<double>.available(
        value: total,
        readAt: endTime,
        dataTypes: _typeNames(types),
      );
    } catch (error) {
      return _failedRead<double>(error, types, endTime);
    }
  }

  Future<void> _persistDailyRead(
    DailyHealthRead result,
    SleepNightDetail? tonight,
  ) async {
    await _db.transaction(() async {
      await _applyMetricRead(result.dateIso, 'steps', result.steps);
      await _persistTonight(result.dateIso, result.sleepHours, tonight);
      await _applyMetricRead(result.dateIso, 'active_kcal', result.activeKcal);
      await _applyMetricRead(result.dateIso, 'resting_hr', result.restingHr);
      await _applyMetricRead(result.dateIso, 'water_ml', result.waterMl);
      await _applyMetricRead(result.dateIso, 'food_kcal', result.foodKcal);
      await _applyMetricRead(result.dateIso, 'weight_kg', result.weightKg);
    });
  }

  Future<void> _applyMetricRead(
    String dateIso,
    String kind,
    HealthRead<double> read,
  ) async {
    if (read.status == HealthReadStatus.available && read.value != null) {
      await _deleteMetric(dateIso, kind);
      await _db
          .into(_db.healthSamples)
          .insert(
            HealthSamplesCompanion.insert(
              dateIso: dateIso,
              kind: kind,
              value: read.value!,
            ),
          );
      return;
    }

    // Apple writes the day's resting heart rate late, and reads nothing once
    // access is taken away: an empty answer there says nothing about the
    // figure already stored.
    if (read.status == HealthReadStatus.empty && kind != 'resting_hr') {
      await _deleteMetric(dateIso, kind);
    }
  }

  Future<void> _deleteMetric(String dateIso, String kind) {
    return (_db.delete(
      _db.healthSamples,
    )..where((t) => t.dateIso.equals(dateIso) & t.kind.equals(kind))).go();
  }

  List<double> _numericValues(List<HealthDataPoint> data) {
    return [
      for (final point in data)
        if (_numericValue(point) != null) _numericValue(point)!,
    ];
  }

  double? _numericValue(HealthDataPoint point) {
    final value = point.value;
    if (value is NumericHealthValue) {
      return value.numericValue.toDouble();
    }
    return null;
  }

  HealthRead<T> _failedRead<T>(
    Object error,
    List<HealthDataType> types,
    DateTime readAt,
  ) {
    final message = error.toString().toLowerCase();
    if (message.contains('permission') ||
        message.contains('authorization') ||
        message.contains('denied')) {
      return HealthRead<T>.denied(
        readAt: readAt,
        dataTypes: _typeNames(types),
        error: error,
      );
    }
    if (message.contains('unavailable') ||
        message.contains('unsupported') ||
        message.contains('not installed') ||
        message.contains('not available') ||
        message.contains('no activity')) {
      return HealthRead<T>.unavailable(
        readAt: readAt,
        dataTypes: _typeNames(types),
        error: error,
      );
    }
    return HealthRead<T>.error(
      readAt: readAt,
      dataTypes: _typeNames(types),
      error: error,
    );
  }

  List<String> _typeNames(List<HealthDataType> types) {
    return [for (final type in types) type.name];
  }

  /// Reads period / menstruation flow records from Apple Health / Health Connect.
  /// Used to sync Flo, Clue, Samsung Health, or native Health period logs into Herculex.
  Future<List<DateTime>> readPeriodDays({int lookbackDays = 60}) async {
    try {
      await _health.configure();
      final now = _clock.now();
      final startTime = now.addDays(-lookbackDays);
      final points = await _health.getHealthDataFromTypes(
        types: [HealthDataType.MENSTRUATION_FLOW],
        startTime: startTime,
        endTime: now,
      );

      final days = <DateTime>{};
      for (final pt in points) {
        final start = pt.dateFrom;
        days.add(DateTime(start.year, start.month, start.day));
      }
      final sorted = days.toList()..sort((a, b) => a.compareTo(b));
      return sorted;
    } catch (_) {
      return [];
    }
  }

  String _formatDateIso(DateTime dt) {
    return "${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}";
  }
}
