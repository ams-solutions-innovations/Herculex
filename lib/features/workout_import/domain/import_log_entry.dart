/// One line of the import logbook, and the summaries the import screen shows.
///
/// Pure Dart: no Flutter, no Drift.
library;

import 'package:herculex/features/workout_import/domain/imported_workout.dart';
import 'package:herculex/features/workout_import/domain/replace_review.dart';

/// What an import would do, shown before the user confirms.
class ImportPreview {
  final int newWorkouts;
  final int newSets;

  /// Already imported earlier (same workout in the source app).
  final int alreadyImported;

  /// Overlapping a workout logged in Herculex at the same time.
  final int overlapping;
  final DateTime? firstWorkout;
  final DateTime? lastWorkout;

  /// The new workouts themselves, oldest first.
  final List<ImportedWorkout> fresh;

  /// Health summaries this import describes in full, each with the workout
  /// that would replace it. The user decides each pair before anything is
  /// written.
  final List<ReplacePair> replacePairs;

  const ImportPreview({
    required this.newWorkouts,
    required this.newSets,
    required this.alreadyImported,
    required this.overlapping,
    this.firstWorkout,
    this.lastWorkout,
    this.fresh = const [],
    this.replacePairs = const [],
  });

  int get replacedSummaries => replacePairs.length;
}

class ImportLogEntry {
  final String id;
  final ImportSource source;
  final DateTime importedAt;
  final int workouts;
  final int sets;
  final int skipped;

  /// Custom exercises the import created because nothing matched.
  final List<String> createdExercises;

  /// `sessionUuid` of every session this import created; Undo deletes these.
  final List<String> sessionUuids;

  /// Set once the import has been undone. The entry stays in the logbook.
  final DateTime? undoneAt;

  const ImportLogEntry({
    required this.id,
    required this.source,
    required this.importedAt,
    required this.workouts,
    required this.sets,
    required this.skipped,
    required this.createdExercises,
    required this.sessionUuids,
    this.undoneAt,
  });

  bool get isUndone => undoneAt != null;

  ImportLogEntry markUndone(DateTime at) => ImportLogEntry(
    id: id,
    source: source,
    importedAt: importedAt,
    workouts: workouts,
    sets: sets,
    skipped: skipped,
    createdExercises: createdExercises,
    sessionUuids: sessionUuids,
    undoneAt: at,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'source': source.id,
    'importedAt': importedAt.toUtc().toIso8601String(),
    'workouts': workouts,
    'sets': sets,
    'skipped': skipped,
    'createdExercises': createdExercises,
    'sessionUuids': sessionUuids,
    if (undoneAt != null) 'undoneAt': undoneAt!.toUtc().toIso8601String(),
  };

  /// Null when [json] is not a valid entry (e.g. written by a newer build).
  static ImportLogEntry? fromJson(Object? json) {
    if (json is! Map) return null;
    final source = ImportSource.fromId('${json['source']}');
    final importedAt = DateTime.tryParse('${json['importedAt']}');
    final id = json['id'];
    if (source == null || importedAt == null || id is! String) return null;
    final undone = json['undoneAt'];
    return ImportLogEntry(
      id: id,
      source: source,
      importedAt: importedAt.toLocal(),
      workouts: _int(json['workouts']),
      sets: _int(json['sets']),
      skipped: _int(json['skipped']),
      createdExercises: _strings(json['createdExercises']),
      sessionUuids: _strings(json['sessionUuids']),
      undoneAt: undone is String ? DateTime.tryParse(undone)?.toLocal() : null,
    );
  }

  static int _int(Object? value) => value is int ? value : 0;

  static List<String> _strings(Object? value) => value is List
      ? List.unmodifiable(value.whereType<String>())
      : const <String>[];
}
