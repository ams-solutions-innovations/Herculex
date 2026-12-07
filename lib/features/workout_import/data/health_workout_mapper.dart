import 'package:health/health.dart';
import 'package:herculex/features/workout_import/domain/health_workout.dart';

/// Health Connect names the recording app by its package only. Apple Health
/// gives a readable name.
const _androidApps = {
  'com.sec.android.app.shealth': 'Samsung Health',
  'com.google.android.apps.fitness': 'Google Fit',
  'com.fitbit.FitbitMobile': 'Fitbit',
  'com.garmin.android.apps.connectmobile': 'Garmin Connect',
  'com.hevy': 'Hevy',
  'com.strava': 'Strava',
};

/// The workout in [point], or null when it holds something else.
HealthWorkout? healthWorkoutFrom(HealthDataPoint point) {
  final value = point.value;
  if (value is! WorkoutHealthValue) return null;
  final type = value.workoutActivityType;
  final isHealthConnect =
      point.sourcePlatform == HealthPlatformType.googleHealthConnect;
  final appId = point.sourceId.isNotEmpty ? point.sourceId : point.sourceName;
  return HealthWorkout(
    id: point.uuid,
    activity: _activityName(type),
    start: point.dateFrom,
    end: point.dateTo,
    kcal: _positive(
      value.totalEnergyBurned,
      value.totalEnergyBurnedUnit,
      HealthDataUnit.KILOCALORIE,
    ),
    distanceM: _positive(
      value.totalDistance,
      value.totalDistanceUnit,
      HealthDataUnit.METER,
    ),
    appId: appId,
    appName: isHealthConnect ? _androidApps[appId] ?? '' : point.sourceName,
    isWalk:
        type == HealthWorkoutActivityType.WALKING ||
        type == HealthWorkoutActivityType.WALKING_TREADMILL,
  );
}

/// [amount] when it is a real quantity in [expected]. A missing unit is taken
/// as the expected one, which is what both platforms report.
int? _positive(int? amount, HealthDataUnit? unit, HealthDataUnit expected) {
  if (amount == null || amount <= 0) return null;
  if (unit != null && unit != expected) return null;
  return amount;
}

String _activityName(HealthWorkoutActivityType type) => switch (type) {
  HealthWorkoutActivityType.TRADITIONAL_STRENGTH_TRAINING ||
  HealthWorkoutActivityType.STRENGTH_TRAINING ||
  HealthWorkoutActivityType.WEIGHTLIFTING => 'Strength training',
  HealthWorkoutActivityType.HIGH_INTENSITY_INTERVAL_TRAINING => 'HIIT',
  HealthWorkoutActivityType.BIKING => 'Cycling',
  HealthWorkoutActivityType.OTHER => 'Workout',
  _ => _sentenceCase(type.name),
};

/// "CROSS_COUNTRY_SKIING" → "Cross country skiing".
String _sentenceCase(String name) {
  final words = name.toLowerCase().replaceAll('_', ' ');
  return '${words[0].toUpperCase()}${words.substring(1)}';
}
