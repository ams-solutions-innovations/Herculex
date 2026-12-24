/// Close names to offer for a pasted exercise that matched nothing. They are
/// only offered: the user taps one, or a new exercise is created.
///
/// Pure Dart: no Flutter, no Drift.
library;

import 'package:herculex/features/workouts/domain/watch_exercise_resolver.dart'
    show ResolvableExercise;

/// Equipment in order of how close it is to a free weight held in the hand.
const _equipment = [
  'dumbbell',
  'barbell',
  'kettlebell',
  'cable',
  'machine',
  'band',
  'smith',
  'plate',
  'bodyweight',
  'ring',
  'trap',
  'bar',
  'ez',
];

const _filler = {'a', 'the', 'with', 'to', 'of', 'on'};

/// Up to [max] exercises sharing movement words with [title], most shared
/// first. Equipment only breaks ties: sharing "kettlebell" alone says nothing
/// about the movement.
List<ResolvableExercise> suggestExercises(
  String title,
  List<ResolvableExercise> catalog, {
  int max = 3,
}) {
  final wanted = _words(title);
  final movement = wanted.difference(_equipment.toSet());
  final ranked = <(ResolvableExercise, int shared, int extra, int equipment)>[];
  for (final exercise in catalog) {
    final words = _words(exercise.name);
    final theirs = words.difference(_equipment.toSet());
    final shared = movement.intersection(theirs).length;
    if (shared == 0) continue;
    final held = words.intersection(_equipment.toSet());
    final equipment = held.isEmpty
        ? _equipment.length
        : held.any(wanted.contains)
        ? -1
        : _equipment.indexWhere(held.contains);
    ranked.add((exercise, shared, theirs.length - shared, equipment));
  }
  ranked.sort((a, b) {
    var order = b.$2.compareTo(a.$2);
    if (order == 0) order = a.$3.compareTo(b.$3);
    if (order == 0) order = a.$4.compareTo(b.$4);
    return order != 0 ? order : a.$1.name.compareTo(b.$1.name);
  });
  return [for (final r in ranked.take(max)) r.$1];
}

Set<String> _words(String name) => {
  for (final word in name.toLowerCase().split(RegExp('[^a-z0-9]+')))
    if (word.isNotEmpty && !_filler.contains(word))
      // "Triceps" and "Tricep" are one word.
      word.length > 3 && word.endsWith('s')
          ? word.substring(0, word.length - 1)
          : word,
};
