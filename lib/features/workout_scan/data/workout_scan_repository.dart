import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/workout_import/data/workout_import_repository.dart';
import 'package:herculex/features/workout_import/domain/import_exercise_resolver.dart';
import 'package:herculex/features/workout_import/domain/imported_workout.dart';
import 'package:herculex/features/workout_scan/domain/scan_match.dart';
import 'package:herculex/features/workout_scan/domain/scan_window.dart';
import 'package:herculex/features/workout_scan/domain/scanned_workout.dart';
import 'package:herculex/features/workouts/data/templates_repository.dart';

/// A template made from a reviewed draft.
class SavedScanTemplate {
  final WorkoutTemplateData template;
  final List<String> createdExercises;

  const SavedScanTemplate(this.template, this.createdExercises);
}

/// Turns a draft the user has reviewed into a template or a logged workout.
///
/// Nothing here runs before the user chooses: the AI only produced the draft.
/// Names go through the same resolver as an import, so a wrong guess can never
/// merge two exercises' histories.
class WorkoutScanRepository {
  final AppDatabase _db;
  final TemplatesRepository _templates;
  final WorkoutImportRepository _import;

  WorkoutScanRepository(this._db, this._templates, this._import);

  /// What each exercise would become, in order. Writes nothing.
  Future<List<ScanMatch>> match(
    List<ScannedExercise> exercises, {
    ImportSource source = ImportSource.photo,
  }) async {
    final catalog = await _import.catalog();
    final names = {for (final c in catalog) c.id: c.name};
    final resolver = ImportExerciseResolver(catalog);
    return [
      for (final exercise in exercises)
        switch (resolver.resolve(
          source,
          exercise.name,
          exercise.toImportedExercise().sets,
        )) {
          MatchedExercise(:final exerciseId) => ScanMatch.existing(
            names[exerciseId] ?? exercise.name,
          ),
          NewCustomExercise() => const ScanMatch.created(),
        },
    ];
  }

  /// Saves the draft as a template, one set per scanned set. Exercises with
  /// no match become custom exercises first. What a template set cannot hold
  /// (an exercise's note, a hold time) goes into the template's notes.
  Future<SavedScanTemplate> saveAsTemplate(
    ScannedWorkout draft, {
    required String name,
    ImportSource source = ImportSource.photo,
  }) async {
    if (draft.isEmpty) {
      throw ArgumentError.value(draft, 'draft', 'has no exercise');
    }
    final created = <String>[];
    final resolved = await _import.resolveExercises(source, [
      for (final e in draft.exercises) e.toImportedExercise(),
    ], created);
    final template = await _db.transaction(() async {
      final row = await _templates.createTemplate(
        name: name,
        notes: _notesFor(draft),
      );
      for (final exercise in draft.exercises) {
        final match = resolved[exercise.name.trim().toLowerCase()];
        if (match == null) continue;
        await _addExercise(row.id, match.exerciseId, exercise);
      }
      return row;
    });
    return SavedScanTemplate(template, List.unmodifiable(created));
  }

  /// Logs the draft as a finished workout ending at [endedAt], or at the
  /// times of [window]. The session is marked "Imported from Photos" (or
  /// Text) and is listed in the import log, so it can be undone like any
  /// import. A workout that overlaps one logged in
  /// Herculex is skipped: check [ImportOutcome.workouts].
  Future<ImportOutcome> logAsWorkout(
    ScannedWorkout draft, {
    required DateTime endedAt,
    required String title,
    ImportSource source = ImportSource.photo,
    ScanWindow? window,
  }) async {
    if (!draft.hasLoggableSets) {
      throw ArgumentError.value(draft, 'draft', 'has no set to log');
    }
    return _import.importWorkouts(source, [
      draft.toImportedWorkout(endedAt: endedAt, title: title, window: window),
    ]);
  }

  Future<int> undo(List<String> sessionUuids) => _import.undo(sessionUuids);

  Future<void> _addExercise(
    int templateId,
    int exerciseId,
    ScannedExercise exercise,
  ) async {
    final reps = [
      for (final set in exercise.sets)
        if (set.reps != null) set.reps!,
    ];
    final templateExerciseId = await _templates.addExerciseToTemplate(
      templateId: templateId,
      exerciseId: exerciseId,
      targetSets: exercise.sets.isEmpty ? 3 : exercise.sets.length,
      targetRepsMin: reps.isEmpty ? null : reps.reduce((a, b) => a < b ? a : b),
      targetRepsMax: reps.isEmpty ? null : reps.reduce((a, b) => a > b ? a : b),
    );
    final rows = await _templates.getTemplateSets(templateExerciseId);
    for (var i = 0; i < rows.length && i < exercise.sets.length; i++) {
      await _templates.updateTemplateSet(
        rows[i].id,
        targetReps: exercise.sets[i].reps,
        targetWeightKg: exercise.sets[i].weightKg,
      );
    }
  }

  static String? _notesFor(ScannedWorkout draft) {
    final lines = <String>[];
    for (final exercise in draft.exercises) {
      final note = exercise.notes;
      if (note != null) lines.add('${exercise.name}: $note');
      final seconds = [
        for (final set in exercise.sets)
          if (set.durationSeconds != null) set.durationSeconds!,
      ];
      if (seconds.isNotEmpty) {
        final same = seconds.every((s) => s == seconds.first);
        lines.add(
          '${exercise.name}: '
          '${same ? '${seconds.length} × ${seconds.first} s' : seconds.map((s) => '$s s').join(', ')}',
        );
      }
    }
    return lines.isEmpty ? null : lines.join('\n');
  }
}
