import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/analytics/domain/training_snapshot.dart';
import 'package:herculex/features/profile/domain/profile.dart';
import 'package:herculex/features/workouts/domain/workout_energy_estimator.dart';

import 'support/energy_fixtures.dart';

/// João et al. 2021, Front Sports Act Living 3:797604. Fifteen trained men
/// (22.9 y, 183 cm, 83.6 kg), eight machine exercises in a fixed order,
/// ~3 s per rep, 120 s between sets and exercises. Portable gas analysis.
const joao = Profile(
  goal: FitnessGoal.maintenance,
  activityLevel: ActivityLevel.active,
  weightKg: 83.6,
  heightCm: 183,
  ageYears: 23,
  sex: BiologicalSex.male,
);

/// Name, mechanics, primary muscle, movement pattern, kg at 75 % 1RM. Only
/// the chest press load is published (70 kg); the others are plausible
/// machine loads, and load only nudges the model by design.
const _exercises = [
  ('Chest Press', 'compound', 'Chest', 'horizontal_push', 70.0),
  ('Pec Deck', 'isolation', 'Chest', 'isolation', 50.0),
  ('Machine Squat', 'compound', 'Quads', 'squat', 110.0),
  ('Lat Pulldown', 'compound', 'Lats', 'vertical_pull', 65.0),
  ('Biceps Curl', 'isolation', 'Biceps', 'isolation', 30.0),
  ('Triceps Extension', 'isolation', 'Triceps', 'isolation', 35.0),
  ('Hamstring Curl', 'isolation', 'Hamstrings', 'isolation', 45.0),
  ('Machine Crunch', 'isolation', 'Abs', 'isolation', 40.0),
];

/// Measured within-session energy above rest. Table 4 gives litres of O2
/// (AE during the session, ANE from lactate), converted at the paper's
/// 5.05 kcal/L. Post-session EPOC is excluded, as the app excludes it.
/// The band spans two resting baselines: Mifflin–St Jeor for this group
/// (1.30 kcal/min, high end) and the paper's measured RMR (1.66, low end).
({double low, double high}) _measuredNet(double aeL, double aneL, double min) {
  final gross = (aeL + aneL) * 5.05;
  return (low: gross - 2395.47 / 1440 * min, high: gross - 1870.7 / 1440 * min);
}

WorkoutEnergyEstimate _session({
  required int sets,
  required int reps,
  required double loadFactor,
  required double minutes,
}) {
  final work = reps * 3;
  final entries = <ResolvedSet>[];
  var at = 60;
  var id = 1;
  for (final (name, mechanics, muscle, pattern, kg) in _exercises) {
    for (var s = 0; s < sets; s++) {
      if (id > 1) at += 120;
      at += work;
      entries.add(
        entry(
          id: id++,
          name: name,
          mechanics: mechanics,
          muscle: muscle,
          pattern: pattern,
          reps: reps,
          weight: kg * loadFactor,
          rpe: null,
          atSeconds: at,
        ),
      );
    }
  }
  return estimate(entries, seconds: (minutes * 60).round(), person: joao);
}

void main() {
  final protocols = {
    'LS 2x15 @60%': (
      model: _session(sets: 2, reps: 15, loadFactor: 0.8, minutes: 44.0),
      measured: _measuredNet(42.80, 2.21, 44.0),
    ),
    'IS 3x10 @75%': (
      model: _session(sets: 3, reps: 10, loadFactor: 1.0, minutes: 61.4),
      measured: _measuredNet(59.25, 1.99, 61.4),
    ),
    'HS 6x5 @90%': (
      model: _session(sets: 6, reps: 5, loadFactor: 1.2, minutes: 116.0),
      measured: _measuredNet(107.12, 2.20, 116.0),
    ),
  };

  // The constants were fitted to these sessions, so this guards against
  // drift rather than proving accuracy. Before the 2026-11 rework the model
  // showed 70 / 80 / 105 kcal here: rest was costed as standing still.
  for (final MapEntry(key: name, value: p) in protocols.entries) {
    test('$name lands near the measured session cost', () {
      expect(p.model.modelKcal, greaterThan(p.measured.low * 0.9));
      expect(p.model.modelKcal, lessThan(p.measured.high * 1.05));
      // The shown number stays below what was measured.
      expect(p.model.activeKcal, lessThan(p.measured.high));
    });
  }

  test('rest and recovery carry most of a long-rest session', () {
    final hs = protocols['HS 6x5 @90%']!.model;
    expect(hs.recoveryKcal + hs.activeRestKcal, greaterThan(hs.workKcal * 3));
  });

  test('an ordinary hour of free weights stays within 4–8 kcal/min gross', () {
    // Stronger by Science's reading of the same literature: ~6 kcal/min
    // including rest, nearly everyone between 4 and 8.
    const lifts = [
      ('Back Squat', 'compound', 'Quads', 'squat', 100.0, 8),
      ('Bench Press', 'compound', 'Chest', 'horizontal_push', 80.0, 8),
      ('Barbell Row', 'compound', 'Lats', 'horizontal_pull', 70.0, 10),
      ('Romanian Deadlift', 'compound', 'Hamstrings', 'hinge', 90.0, 10),
      ('Lateral Raise', 'isolation', 'Shoulders', 'isolation', 10.0, 15),
    ];
    final entries = <ResolvedSet>[];
    var at = 60;
    var id = 1;
    for (final (name, mechanics, muscle, pattern, kg, reps) in lifts) {
      for (var s = 0; s < 4; s++) {
        if (id > 1) at += 150;
        at += reps * 3;
        entries.add(
          entry(
            id: id++,
            name: name,
            mechanics: mechanics,
            muscle: muscle,
            pattern: pattern,
            reps: reps,
            weight: kg,
            atSeconds: at,
          ),
        );
      }
    }
    final minutes = (at + 60) / 60;
    final result = estimate(entries, seconds: at + 60);
    final resting = WorkoutEnergyEstimator.restingKcalPerMinute(
      weightKg: 80,
      profile: profile,
    );
    final gross = result.modelKcal / minutes + resting;
    expect(gross, inInclusiveRange(4, 8));
  });
}
