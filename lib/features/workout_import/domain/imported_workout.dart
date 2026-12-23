/// A workout read from another app's export, before it touches the database.
///
/// Pure Dart: no Flutter, no Drift.
library;

/// The apps an import can come from. [label] is what the user sees.
enum ImportSource {
  hevy('hevy', 'Hevy'),
  appleHealth('apple_health', 'Apple Health'),
  healthConnect('health_connect', 'Health Connect'),

  /// A workout read from screenshots and confirmed by the user.
  photo('workout_photo', 'Photos'),

  /// A workout read from pasted text and confirmed by the user.
  text('workout_text', 'Text');

  final String id;
  final String label;
  const ImportSource(this.id, this.label);

  /// A health store holds a summary of a workout, never its sets.
  bool get isHealth => this == appleHealth || this == healthConnect;

  static ImportSource? fromId(String id) {
    for (final source in values) {
      if (source.id == id) return source;
    }
    return null;
  }
}

/// First line of the notes on every imported session. The Sessions list and
/// the import screen recognise imported sessions by it.
String importedNotePrefix(ImportSource source) =>
    'Imported from ${source.label}';

/// The source a session was imported from, or null for one logged here.
ImportSource? importSourceOf(String? notes) {
  if (notes == null) return null;
  for (final source in ImportSource.values) {
    if (notes.startsWith(importedNotePrefix(source))) return source;
  }
  return null;
}

class ImportedSet {
  /// Null when the app recorded no weight (bodyweight work, timed holds).
  final double? weightKg;
  final int? reps;
  final double? distanceM;
  final int? durationSeconds;

  /// 1–10, null when not recorded.
  final double? rpe;
  final bool isWarmup;
  final bool isDropSet;

  const ImportedSet({
    this.weightKg,
    this.reps,
    this.distanceM,
    this.durationSeconds,
    this.rpe,
    this.isWarmup = false,
    this.isDropSet = false,
  });

  bool get hasWeight => (weightKg ?? 0) > 0;
  bool get hasReps => (reps ?? 0) > 0;
  bool get isTimed => (durationSeconds ?? 0) > 0 && !hasReps;
}

class ImportedExercise {
  /// The exercise's name in the source app, e.g. "Bench Press (Barbell)".
  final String title;

  /// Exercises sharing a non-null id were done as a superset.
  final String? supersetId;
  final String? notes;
  final List<ImportedSet> sets;

  const ImportedExercise({
    required this.title,
    required this.sets,
    this.supersetId,
    this.notes,
  });
}

class ImportedWorkout {
  final String title;
  final DateTime startedAt;
  final DateTime endedAt;
  final String? description;
  final List<ImportedExercise> exercises;

  /// The source's own id for this workout, when it has one. Health entries
  /// do; a Hevy export does not.
  final String? externalId;

  /// Energy the source recorded, null when it did not.
  final int? caloriesKcal;

  const ImportedWorkout({
    required this.title,
    required this.startedAt,
    required this.endedAt,
    required this.exercises,
    this.description,
    this.externalId,
    this.caloriesKcal,
  });

  int get setCount =>
      exercises.fold(0, (sum, exercise) => sum + exercise.sets.length);

  /// Stable identity of this workout in its source app. Importing the same
  /// export twice produces the same key, which is how duplicates are skipped.
  String sourceKey(ImportSource source) => externalId != null
      ? '${source.id}|$externalId'
      : '${source.id}|$title|${startedAt.toIso8601String()}|'
            '${endedAt.toIso8601String()}';
}
