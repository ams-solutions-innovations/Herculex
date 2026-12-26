import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/workout_import/domain/hevy_exercise_map.dart';
import 'package:herculex/features/workout_import/domain/import_exercise_resolver.dart';
import 'package:herculex/features/workout_import/domain/imported_workout.dart';
import 'package:herculex/features/workouts/domain/watch_exercise_resolver.dart'
    show ResolvableExercise;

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

  test('every exercise built into Hevy lands on a Herculex exercise', () {
    final resolver = ImportExerciseResolver([
      for (final (i, e) in catalog.indexed)
        ResolvableExercise(
          id: i,
          slug: e['slug'] as String,
          name: e['name'] as String,
          aliases: (e['aka'] as List).cast<String>(),
        ),
    ]);
    final titles = File(
      'test/fixtures/hevy_text/builtin_exercise_titles.txt',
    ).readAsLinesSync();
    expect(titles, hasLength(446));
    final unknown = [
      for (final title in titles)
        if (resolver.resolve(ImportSource.hevy, title, const [
              ImportedSet(reps: 5),
            ])
            is NewCustomExercise)
          title,
    ];
    expect(unknown, isEmpty);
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
    for (final title in [
      'Chest Dip (Assisted)',
      'Triceps Dip (Assisted)',
      'Chin Up (Assisted)',
    ]) {
      expect(hevyTargetFor(title)?.dropWeight, isTrue, reason: title);
    }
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
