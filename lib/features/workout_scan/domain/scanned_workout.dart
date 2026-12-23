/// A workout read from screenshots, before the user has confirmed anything.
///
/// The AI only reads what the images show; nothing here is saved until the
/// user reviews it and chooses "Save as template" or "Log as workout".
///
/// Pure Dart: no Flutter, no Drift.
library;

import 'package:herculex/features/workout_import/domain/imported_workout.dart';
import 'package:herculex/features/workout_scan/domain/scan_window.dart';

const _kgPerLb = 0.45359237;

/// A screenshot has no times, so a logged workout's length is estimated.
const _minutesPerSet = 2.5;
const _shortestWorkout = Duration(minutes: 15);
const _longestWorkout = Duration(hours: 2);

class ScannedSet {
  /// Null when the images showed none: the user fills it in or leaves it.
  final int? reps;
  final double? weightKg;
  final int? durationSeconds;

  const ScannedSet({this.reps, this.weightKg, this.durationSeconds});

  /// A set with nothing in it records nothing, so it is never logged.
  bool get hasValues => reps != null || durationSeconds != null;

  ScannedSet copyWith({
    int? reps,
    double? weightKg,
    int? durationSeconds,
    bool clearReps = false,
    bool clearWeight = false,
  }) => ScannedSet(
    reps: clearReps ? null : reps ?? this.reps,
    weightKg: clearWeight ? null : weightKg ?? this.weightKg,
    durationSeconds: durationSeconds ?? this.durationSeconds,
  );
}

class ScannedExercise {
  /// As written in the image. The importer's resolver maps it to a catalog
  /// exercise, or a new custom one, for the review.
  final String name;
  final String? notes;
  final List<ScannedSet> sets;

  const ScannedExercise({required this.name, this.notes, this.sets = const []});

  ScannedExercise copyWith({
    String? name,
    String? notes,
    List<ScannedSet>? sets,
  }) => ScannedExercise(
    name: name ?? this.name,
    notes: notes ?? this.notes,
    sets: sets ?? this.sets,
  );

  List<ScannedSet> get loggableSets => [
    for (final set in sets)
      if (set.hasValues) set,
  ];

  /// Every set, loggable or not: what the resolver reads to describe a new
  /// custom exercise.
  ImportedExercise toImportedExercise() => ImportedExercise(
    title: name,
    notes: notes,
    sets: [
      for (final set in sets)
        ImportedSet(
          weightKg: set.weightKg,
          reps: set.reps,
          durationSeconds: set.durationSeconds,
        ),
    ],
  );
}

class ScannedWorkout {
  final String? title;
  final List<ScannedExercise> exercises;

  /// How many of the images sent the reading is based on.
  final int photosAnalyzed;

  /// When the workout began, if the text it was read from says so.
  final DateTime? startedAt;

  /// Whether Herculex AI read it, and so may have misread a number.
  final bool readByAi;

  const ScannedWorkout({
    this.title,
    this.exercises = const [],
    this.photosAnalyzed = 0,
    this.startedAt,
    this.readByAi = false,
  });

  /// Reads the `workout_plan_photo` result. Lenient on purpose: the function
  /// already whitelists it, but a row that is not usable is skipped here
  /// rather than failing the whole review.
  factory ScannedWorkout.fromResult(Map<String, dynamic> result) {
    final factor = '${result['weightUnit']}'.toLowerCase() == 'lb'
        ? _kgPerLb
        : 1.0;
    final rawExercises = result['exercises'];
    final exercises = <ScannedExercise>[];
    if (rawExercises is List) {
      for (final raw in rawExercises) {
        if (raw is! Map) continue;
        final name = _text(raw['name']);
        if (name == null) continue;
        final rawSets = raw['sets'];
        exercises.add(
          ScannedExercise(
            name: name,
            notes: _text(raw['notes']),
            sets: [
              if (rawSets is List)
                for (final set in rawSets)
                  if (set is Map) _set(set, factor),
            ],
          ),
        );
      }
    }
    return ScannedWorkout(
      title: _text(result['title']),
      exercises: List.unmodifiable(exercises),
      photosAnalyzed: _int(result['photosAnalyzed']) ?? 0,
      readByAi: true,
    );
  }

  bool get isEmpty => exercises.isEmpty;

  int get setCount =>
      exercises.fold(0, (sum, exercise) => sum + exercise.sets.length);

  /// Whether "Log as workout" has anything to record.
  bool get hasLoggableSets =>
      exercises.any((exercise) => exercise.loggableSets.isNotEmpty);

  ScannedWorkout copyWith({
    String? title,
    List<ScannedExercise>? exercises,
    bool clearTitle = false,
  }) => ScannedWorkout(
    title: clearTitle ? null : title ?? this.title,
    exercises: exercises ?? this.exercises,
    photosAnalyzed: photosAnalyzed,
    startedAt: startedAt,
    readByAi: readByAi,
  );

  ScannedWorkout withoutExercise(int index) => copyWith(
    exercises: [
      for (var i = 0; i < exercises.length; i++)
        if (i != index) exercises[i],
    ],
  );

  ScannedWorkout withExercise(int index, ScannedExercise exercise) => copyWith(
    exercises: [
      for (var i = 0; i < exercises.length; i++)
        i == index ? exercise : exercises[i],
    ],
  );

  /// How long the loggable sets likely took, between 15 minutes and 2 hours.
  Duration get estimatedLength {
    final sets = exercises.fold(0, (sum, e) => sum + e.loggableSets.length);
    final length = Duration(minutes: (sets * _minutesPerSet).round());
    if (length < _shortestWorkout) return _shortestWorkout;
    return length > _longestWorkout ? _longestWorkout : length;
  }

  /// The workout as a finished session. With a [window] its times and
  /// calories are used as they are. Without one it ends at [endedAt], and the
  /// start is an estimate from the number of sets, between 15 minutes and
  /// 2 hours. Sets with nothing in them are left out, and so is an exercise
  /// that has none left.
  ImportedWorkout toImportedWorkout({
    required DateTime endedAt,
    required String title,
    ScanWindow? window,
  }) {
    final imported = <ImportedExercise>[
      for (final exercise in exercises)
        if (exercise.loggableSets.isNotEmpty)
          ImportedExercise(
            title: exercise.name,
            notes: exercise.notes,
            sets: [
              for (final set in exercise.loggableSets)
                ImportedSet(
                  weightKg: set.weightKg,
                  reps: set.reps,
                  durationSeconds: set.durationSeconds,
                ),
            ],
          ),
    ];
    return ImportedWorkout(
      title: title,
      startedAt: window?.startedAt ?? endedAt.subtract(estimatedLength),
      endedAt: window?.endedAt ?? endedAt,
      caloriesKcal: window?.caloriesKcal,
      exercises: imported,
    );
  }
}

String? _text(Object? value) {
  if (value is! String) return null;
  final text = value.trim();
  return text.isEmpty ? null : text;
}

int? _int(Object? value) => value is num ? value.round() : null;

ScannedSet _set(Map<Object?, Object?> raw, double kgPerUnit) {
  final reps = raw['reps'];
  final weight = raw['weight'];
  final duration = raw['durationSeconds'];
  return ScannedSet(
    reps: reps is num && reps > 0 ? reps.round() : null,
    weightKg: weight is num && weight.isFinite && weight >= 0
        ? weight.toDouble() * kgPerUnit
        : null,
    durationSeconds: duration is num && duration > 0 ? duration.round() : null,
  );
}
