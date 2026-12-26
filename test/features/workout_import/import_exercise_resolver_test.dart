import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/workout_import/domain/import_exercise_resolver.dart';
import 'package:herculex/features/workout_import/domain/imported_workout.dart';
import 'package:herculex/features/workouts/domain/watch_exercise_resolver.dart'
    show ResolvableExercise;

const _sets = [ImportedSet(weightKg: 16, reps: 5)];

const _catalog = [
  ResolvableExercise(
    id: 1,
    slug: 'kettlebell-thruster',
    name: 'Kettlebell Thruster',
    aliases: ['Double Kettlebell Thruster'],
  ),
  ResolvableExercise(id: 2, slug: 'goblet-squat', name: 'Goblet Squat'),
  ResolvableExercise(
    id: 3,
    slug: 'dumbbell-hip-thrust',
    name: 'Dumbbell Hip Thrust',
  ),
  ResolvableExercise(
    id: 4,
    slug: 'kettlebell-row',
    name: 'Kettlebell Row',
    aliases: ['Bent-Over Kettlebell Row'],
  ),
  ResolvableExercise(id: 5, slug: 'arch-hold', name: 'Hold Superman'),
  ResolvableExercise(id: 6, slug: 'superman', name: 'Superman (Hold)'),
  ResolvableExercise(
    id: 7,
    slug: 'cable-fly-high-to-low',
    name: 'Cable Fly (High to Low)',
  ),
];

/// Created by an earlier Hevy import, and used in the user's templates.
const _own = [
  ResolvableExercise(id: 101, name: 'Thruster (Kettlebell)'),
  ResolvableExercise(id: 102, name: 'Kettlebell Goblet Squat'),
];

int? _match(
  List<ResolvableExercise> exercises,
  String title, {
  ImportSource source = ImportSource.text,
}) => switch (ImportExerciseResolver(exercises).resolve(source, title, _sets)) {
  MatchedExercise(:final exerciseId) => exerciseId,
  NewCustomExercise() => null,
};

void main() {
  group('an exercise the user already has under that exact name', () {
    for (final source in [ImportSource.text, ImportSource.hevy]) {
      test('wins over the Hevy list (${source.id})', () {
        const all = [..._catalog, ..._own];
        expect(_match(all, 'Thruster (Kettlebell)', source: source), 101);
        expect(_match(all, 'kettlebell goblet squat ', source: source), 102);
      });
    }

    test('without one, the Hevy list still finds the catalog exercise', () {
      expect(_match(_catalog, 'Thruster (Kettlebell)'), 1);
      expect(_match(_catalog, 'Kettlebell Goblet Squat'), 2);
    });
  });

  group('the same words in another order', () {
    test('are the same exercise', () {
      expect(_match(_catalog, 'Hip Thrust (Dumbbell)'), 3);
      expect(_match(_catalog, 'Kettlebell Bent Over Row'), 4);
      expect(_match(_catalog, 'KB Rows'), 4);
    });

    test('but other equipment is another exercise', () {
      expect(_match(_catalog, 'Hip Thrust (Kettlebell)'), isNull);
      expect(_match(_catalog, 'Hip Thrust'), isNull);
    });

    test('nothing is guessed when two exercises fit', () {
      expect(_match(_catalog, 'Superman Holds'), isNull);
    });

    test('"high to low" is never read as "low to high"', () {
      expect(_match(_catalog, 'Cable Fly (Low to High)'), isNull);
    });
  });
}
