import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/workout_import/domain/hevy_exercise_map.dart';
import 'package:herculex/features/workout_import/domain/import_exercise_resolver.dart';
import 'package:herculex/features/workout_import/domain/imported_workout.dart';

void main() {
  final catalog =
      (jsonDecode(File('assets/data/exercises.json').readAsStringSync())
              as List)
          .cast<Map<String, dynamic>>();
  final slugs = {for (final e in catalog) e['slug'] as String};

  test('every Hevy target exists in the bundled catalog', () {
    final missing = [
      for (final entry in hevyExerciseTargets.entries)
        if (!slugs.contains(entry.value.slug))
          '${entry.key} → ${entry.value.slug}',
    ];
    expect(missing, isEmpty);
  });

  test('keys are lowercase so lookups are case-insensitive', () {
    for (final key in hevyExerciseTargets.keys) {
      expect(key, key.toLowerCase());
    }
    expect(
      hevyTargetFor('  Bench Press (Barbell) ')?.slug,
      'barbell-bench-press',
    );
  });

  test('band assistance is never imported as load', () {
    expect(hevyTargetFor('Pull Up (Band)')?.dropWeight, isTrue);
    // The assisted machine's weight is counterweight, which Herculex reads.
    expect(
      hevyTargetFor('Pull Up (Assisted)')?.slug,
      'assisted-pull-up-machine-wide-grip',
    );
  });

  group('describeCustomExercise', () {
    test(
      'guesses the muscle from the name instead of falling back to core',
      () {
        final spec = describeCustomExercise('Triceps Extension (Cable)', const [
          ImportedSet(weightKg: 20, reps: 10),
        ]);
        expect(spec.primaryMuscles, ['Triceps']);
        expect(spec.equipment, 'Cable');
        expect(spec.loggingMetric, 'weight_reps');
      },
    );

    test('timed-only entries become cardio', () {
      final spec = describeCustomExercise('Warm Up', const [
        ImportedSet(durationSeconds: 300),
      ]);
      expect(spec.category, 'cardio');
      expect(spec.loggingMetric, 'time');
    });

    test('reps-only bodyweight work logs reps', () {
      final spec = describeCustomExercise('Crunch', const [
        ImportedSet(reps: 20),
      ]);
      expect(spec.loggingMetric, 'reps');
      expect(spec.primaryMuscles, ['Abs']);
    });
  });
}
