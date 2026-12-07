import 'package:flutter_test/flutter_test.dart';
import 'package:health/health.dart';
import 'package:herculex/features/workout_import/data/health_workout_mapper.dart';

HealthDataPoint _point({
  HealthWorkoutActivityType activity = HealthWorkoutActivityType.RUNNING,
  int? kcal = 410,
  HealthDataUnit? kcalUnit = HealthDataUnit.KILOCALORIE,
  int? distance = 7234,
  HealthDataUnit? distanceUnit = HealthDataUnit.METER,
  HealthPlatformType platform = HealthPlatformType.appleHealth,
  String sourceId = 'com.strava.stravaride',
  String sourceName = 'Strava',
  HealthValue? value,
}) => HealthDataPoint(
  uuid: 'abc',
  value:
      value ??
      WorkoutHealthValue(
        workoutActivityType: activity,
        totalEnergyBurned: kcal,
        totalEnergyBurnedUnit: kcalUnit,
        totalDistance: distance,
        totalDistanceUnit: distanceUnit,
      ),
  type: HealthDataType.WORKOUT,
  unit: HealthDataUnit.NO_UNIT,
  dateFrom: DateTime(2026, 12, 1, 7),
  dateTo: DateTime(2026, 12, 1, 7, 40),
  sourcePlatform: platform,
  sourceDeviceId: 'device',
  sourceId: sourceId,
  sourceName: sourceName,
);

void main() {
  test('reads times, energy, distance and the recording app', () {
    final workout = healthWorkoutFrom(_point())!;

    expect(workout.id, 'abc');
    expect(workout.activity, 'Running');
    expect(workout.start, DateTime(2026, 12, 1, 7));
    expect(workout.length, const Duration(minutes: 40));
    expect(workout.kcal, 410);
    expect(workout.distanceM, 7234);
    expect(workout.appId, 'com.strava.stravaride');
    expect(workout.appName, 'Strava');
    expect(workout.isWalk, isFalse);
  });

  test('names activities the way a person would', () {
    String nameOf(HealthWorkoutActivityType type) =>
        healthWorkoutFrom(_point(activity: type))!.activity;

    expect(
      nameOf(HealthWorkoutActivityType.TRADITIONAL_STRENGTH_TRAINING),
      'Strength training',
    );
    expect(
      nameOf(HealthWorkoutActivityType.WEIGHTLIFTING),
      'Strength training',
    );
    expect(
      nameOf(HealthWorkoutActivityType.HIGH_INTENSITY_INTERVAL_TRAINING),
      'HIIT',
    );
    expect(nameOf(HealthWorkoutActivityType.BIKING), 'Cycling');
    expect(
      nameOf(HealthWorkoutActivityType.CROSS_COUNTRY_SKIING),
      'Cross country skiing',
    );
    expect(nameOf(HealthWorkoutActivityType.OTHER), 'Workout');
  });

  test('walking, outdoors or on a treadmill, is marked as a walk', () {
    for (final type in [
      HealthWorkoutActivityType.WALKING,
      HealthWorkoutActivityType.WALKING_TREADMILL,
    ]) {
      expect(healthWorkoutFrom(_point(activity: type))!.isWalk, isTrue);
    }
  });

  test('zero or unknown units mean no value', () {
    final workout = healthWorkoutFrom(
      _point(kcal: 0, distance: 3, distanceUnit: HealthDataUnit.MILE),
    )!;

    expect(workout.kcal, isNull);
    expect(workout.distanceM, isNull);
  });

  test('Health Connect package names become app names', () {
    String nameOf(String package) => healthWorkoutFrom(
      _point(
        platform: HealthPlatformType.googleHealthConnect,
        sourceId: package,
        sourceName: package,
      ),
    )!.appName;

    expect(nameOf('com.sec.android.app.shealth'), 'Samsung Health');
    expect(nameOf('com.strava'), 'Strava');
    expect(nameOf('org.example.unknown'), isEmpty);
  });

  test('anything that is not a workout is ignored', () {
    expect(
      healthWorkoutFrom(_point(value: NumericHealthValue(numericValue: 1))),
      isNull,
    );
  });
}
