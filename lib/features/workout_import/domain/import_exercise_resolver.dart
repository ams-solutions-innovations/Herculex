/// Decides which Herculex exercise an imported exercise title becomes.
///
/// Order: the hand-checked Hevy list, then an exact name or alias match
/// (which also finds custom exercises an earlier import created), then an
/// exact match ignoring punctuation. Anything else becomes a new custom
/// exercise under the source app's name. Guessing is not allowed here,
/// because a wrong match merges two exercises' PR histories.
///
/// Pure Dart: no Flutter, no Drift.
library;

import 'package:herculex/features/workout_import/domain/hevy_exercise_map.dart';
import 'package:herculex/features/workout_import/domain/imported_workout.dart';
import 'package:herculex/features/workouts/domain/watch_exercise_resolver.dart'
    show ResolvableExercise, normalizeName;

sealed class ExerciseResolution {
  const ExerciseResolution();
}

/// Use an existing catalog row.
final class MatchedExercise extends ExerciseResolution {
  final int exerciseId;

  /// See [HevyExerciseTarget.dropWeight].
  final bool dropWeight;
  const MatchedExercise(this.exerciseId, {this.dropWeight = false});
}

/// Create a custom exercise with this description.
final class NewCustomExercise extends ExerciseResolution {
  final String name;
  final String equipment;
  final String modality;
  final String loggingMetric;
  final String category;
  final String? movementPattern;
  final List<String> primaryMuscles;

  const NewCustomExercise({
    required this.name,
    required this.equipment,
    required this.modality,
    required this.loggingMetric,
    required this.category,
    required this.primaryMuscles,
    this.movementPattern,
  });
}

class ImportExerciseResolver {
  final Map<String, ResolvableExercise> _bySlug;
  final Map<String, ResolvableExercise> _byName;
  final Map<String, ResolvableExercise> _byAlias;
  final Map<String, ResolvableExercise> _byNormalized;

  ImportExerciseResolver._(
    this._bySlug,
    this._byName,
    this._byAlias,
    this._byNormalized,
  );

  factory ImportExerciseResolver(Iterable<ResolvableExercise> catalog) {
    final bySlug = <String, ResolvableExercise>{};
    final byName = <String, ResolvableExercise>{};
    final byAlias = <String, ResolvableExercise>{};
    final byNormalized = <String, ResolvableExercise>{};
    for (final exercise in catalog) {
      final slug = exercise.slug?.trim().toLowerCase();
      if (slug != null && slug.isNotEmpty) {
        bySlug.putIfAbsent(slug, () => exercise);
      }
      byName.putIfAbsent(exercise.name.trim().toLowerCase(), () => exercise);
      byNormalized.putIfAbsent(normalizeName(exercise.name), () => exercise);
    }
    for (final exercise in catalog) {
      for (final alias in exercise.aliases) {
        final key = alias.trim().toLowerCase();
        if (key.isEmpty) continue;
        byAlias.putIfAbsent(key, () => exercise);
        byNormalized.putIfAbsent(normalizeName(alias), () => exercise);
      }
    }
    return ImportExerciseResolver._(bySlug, byName, byAlias, byNormalized);
  }

  ExerciseResolution resolve(
    ImportSource source,
    String title,
    List<ImportedSet> sets,
  ) {
    // Pasted text is mostly copied from Hevy, so it uses the same names.
    if (source == ImportSource.hevy || source == ImportSource.text) {
      final target = hevyTargetFor(title);
      final hit = target == null ? null : _bySlug[target.slug];
      if (target != null && hit != null) {
        return MatchedExercise(hit.id, dropWeight: target.dropWeight);
      }
    }
    final key = title.trim().toLowerCase();
    final exact = _byName[key] ?? _byAlias[key];
    if (exact != null) return MatchedExercise(exact.id);
    final normalized = normalizeName(title);
    final loose = normalized.isEmpty ? null : _byNormalized[normalized];
    if (loose != null) return MatchedExercise(loose.id);
    return describeCustomExercise(title, sets);
  }
}

/// Equipment named in a trailing "(...)" or anywhere in the title, as
/// (catalog equipment label, modality id).
(String, String) _equipmentFor(String title) {
  final lower = title.toLowerCase();
  const byKeyword = <String, (String, String)>{
    'smith': ('Smith Machine', 'smith'),
    'barbell': ('Barbell', 'barbell'),
    'dumbbell': ('Dumbbell', 'dumbbell'),
    'kettlebel': ('Kettlebell', 'kettlebell'),
    'cable': ('Cable', 'cable'),
    'machine': ('Machine', 'machine_selectorized'),
    'band': ('Band', 'band'),
  };
  for (final entry in byKeyword.entries) {
    if (lower.contains(entry.key)) return entry.value;
  }
  return ('Other', 'other');
}

/// (primary muscle, movement pattern) guessed from the title, so a custom
/// exercise's volume lands on roughly the right muscle instead of the
/// catalog's "Core" fallback. Checked in order; the first hit wins.
const _muscleKeywords = <(String, String, String?)>[
  ('tricep', 'Triceps', 'isolation'),
  ('curl', 'Biceps', 'isolation'),
  ('calf', 'Calves', 'isolation'),
  ('shrug', 'Traps', 'isolation'),
  ('upright row', 'Side Delts', 'vertical_pull'),
  ('lateral raise', 'Side Delts', 'isolation'),
  ('front raise', 'Front Delts', 'isolation'),
  ('rear delt', 'Rear Delts', 'isolation'),
  ('shoulder press', 'Front Delts', 'vertical_push'),
  ('overhead press', 'Front Delts', 'vertical_push'),
  ('pulldown', 'Lats', 'vertical_pull'),
  ('pull up', 'Lats', 'vertical_pull'),
  ('pull-up', 'Lats', 'vertical_pull'),
  ('chin', 'Lats', 'vertical_pull'),
  ('row', 'Lats', 'horizontal_pull'),
  ('deadlift', 'Hamstrings', 'hinge'),
  ('hip thrust', 'Glutes', 'hinge'),
  ('glute', 'Glutes', 'hinge'),
  ('abduct', 'Abductors', 'isolation'),
  ('adduct', 'Adductors', 'isolation'),
  ('leg curl', 'Hamstrings', 'isolation'),
  ('squat', 'Quads', 'squat'),
  ('lunge', 'Quads', 'lunge'),
  ('leg press', 'Quads', 'squat'),
  ('leg extension', 'Quads', 'isolation'),
  ('crunch', 'Abs', 'core'),
  ('leg raise', 'Abs', 'core'),
  ('knee raise', 'Abs', 'core'),
  ('plank', 'Abs', 'core'),
  ('ab ', 'Abs', 'core'),
  ('around the world', 'Abs', 'core'),
  ('fly', 'Chest', 'isolation'),
  ('dip', 'Chest', 'vertical_push'),
  ('bench', 'Chest', 'horizontal_push'),
  ('chest', 'Chest', 'horizontal_push'),
  ('push up', 'Chest', 'horizontal_push'),
  ('press', 'Chest', 'horizontal_push'),
];

NewCustomExercise describeCustomExercise(String title, List<ImportedSet> sets) {
  final name = title.trim();
  final (equipment, modality) = _equipmentFor(name);
  final hasWeight = sets.any((s) => s.hasWeight);
  final hasReps = sets.any((s) => s.hasReps);
  final timedOnly = !hasWeight && !hasReps && sets.any((s) => s.isTimed);
  final metric = hasWeight
      ? 'weight_reps'
      : hasReps
      ? 'reps'
      : timedOnly
      ? 'time'
      : 'weight_reps';
  if (timedOnly) {
    return NewCustomExercise(
      name: name,
      equipment: equipment == 'Other' ? 'Bodyweight' : equipment,
      modality: modality == 'other' ? 'bodyweight' : modality,
      loggingMetric: metric,
      category: 'cardio',
      primaryMuscles: const [],
    );
  }
  final lower = ' ${name.toLowerCase()} ';
  for (final (keyword, muscle, pattern) in _muscleKeywords) {
    if (lower.contains(keyword)) {
      return NewCustomExercise(
        name: name,
        equipment: equipment,
        modality: modality,
        loggingMetric: metric,
        category: 'strength',
        movementPattern: pattern,
        primaryMuscles: [muscle],
      );
    }
  }
  return NewCustomExercise(
    name: name,
    equipment: equipment,
    modality: modality,
    loggingMetric: metric,
    category: 'strength',
    primaryMuscles: const [],
  );
}
