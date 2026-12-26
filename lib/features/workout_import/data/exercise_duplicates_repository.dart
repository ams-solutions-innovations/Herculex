import 'package:drift/drift.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/workout_import/data/workout_import_repository.dart';
import 'package:herculex/features/workout_import/domain/import_exercise_resolver.dart';
import 'package:herculex/features/workout_import/domain/imported_workout.dart';
import 'package:herculex/features/workouts/data/exercise_history_repository.dart';
import 'package:herculex/features/workouts/data/merged_exercises.dart';
import 'package:herculex/features/workouts/data/own_one_rep_max.dart';
import 'package:herculex/features/workouts/domain/equipment_variants.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One of the member's own exercises next to the catalogue exercise it seems
/// to be.
class ExerciseDuplicate {
  const ExerciseDuplicate({
    required this.own,
    required this.options,
    required this.workouts,
    required this.templates,
  });

  final ExerciseCatalogData own;

  /// The likeliest first. More than one when people use the name for either.
  final List<ExerciseCatalogData> options;
  final int workouts;
  final int templates;
}

/// Names lifters use for both exercises, so the app never picks one itself.
const _oftenConfused = <String, String>{
  'kettlebell-thruster': 'kettlebell-push-press',
  'kettlebell-push-press': 'kettlebell-thruster',
  'thruster': 'push-press',
  'push-press': 'thruster',
};

/// Tables besides the history that point at an exercise. Programme pools and
/// rotations stay on the member's own row, which keeps existing.
const _references = <String>[
  'workout_exercises',
  'template_exercises',
  'program_day_exercises',
  'micro_workouts',
  'circuit_exercises',
];

/// Finds the member's own exercises that the catalogue already has, and folds
/// one into the other. Nothing is deleted: the member's exercise is hidden and
/// [undo] brings everything back.
class ExerciseDuplicatesRepository {
  ExerciseDuplicatesRepository(
    this._db,
    this._prefs,
    this._import,
    this._history,
  );

  final AppDatabase _db;
  final SharedPreferences _prefs;
  final WorkoutImportRepository _import;
  final ExerciseHistoryRepository _history;

  Future<List<ExerciseDuplicate>> find() async {
    final decided = MergedExercises.read(_prefs);
    final rows =
        await (_db.select(_db.exerciseCatalog)
              ..where((t) => t.deletedAt.isNull())
              ..orderBy([(t) => OrderingTerm(expression: t.name)]))
            .get();
    final byId = {for (final row in rows) row.id: row};
    final bySlug = {for (final row in rows) ?row.slug: row};
    final resolver = ImportExerciseResolver(
      (await _import.catalog()).where((e) => e.slug != null),
    );
    final duplicates = <ExerciseDuplicate>[];
    for (final own in rows) {
      if (!own.isCustom || own.slug != null || own.syncUuid == null) continue;
      if (decided.isDecided(own.syncUuid)) continue;
      // Hevy's names are the ones most own exercises were made from.
      final match = resolver.resolve(ImportSource.hevy, own.name, const []);
      if (match is! MatchedExercise || match.dropWeight) continue;
      final target = byId[match.exerciseId];
      if (target == null) continue;
      final options = [
        target,
        ?bySlug[_oftenConfused[target.slug]],
      ].where((t) => _history.compatible(own, t)).toList();
      if (options.isEmpty) continue;
      duplicates.add(
        ExerciseDuplicate(
          own: own,
          options: options,
          workouts: await _count('workout_exercises', 'session_id', own.id),
          templates: await _count('template_exercises', 'template_id', own.id),
        ),
      );
    }
    // The ones with the most history matter most.
    return duplicates..sort((a, b) => b.workouts.compareTo(a.workouts));
  }

  /// Moves [own]'s history, templates and own best to [target] and hides it.
  Future<void> merge(
    ExerciseCatalogData own,
    ExerciseCatalogData target,
  ) async {
    final merged = await _db.transaction(() async {
      final transfer = await _moveHistory(own, target);
      return MergedExercise(
        ownId: own.syncUuid!,
        name: own.name,
        slug: target.slug,
        transfer: transfer,
        moved: await _repoint(own, target),
      );
    });
    final maxes = OwnOneRepMaxes.read(_prefs);
    if (maxes.of(own) case final kg? when maxes.of(target) == null) {
      await OwnOneRepMaxes.save(_prefs, target, kg);
    }
    await MergedExercises.save(_prefs, merged);
  }

  /// Moves the finished workouts and returns the transfer's sync id.
  Future<String?> _moveHistory(
    ExerciseCatalogData own,
    ExerciseCatalogData target,
  ) async {
    final entries = await _history.entries(own.id);
    if (entries.isEmpty) return null;
    final supported = equipmentVariantsFor(target);
    final fits = entries.every(
      (e) => supported.contains(e.exercise.equipmentVariant ?? own.modality),
    );
    final id = await _history.transfer(
      await _history.preview(
        sourceId: own.id,
        targetId: target.id,
        entryIds: {for (final e in entries) e.exercise.id},
        equipment: fits ? null : target.modality,
      ),
    );
    final row = await (_db.select(
      _db.exerciseHistoryTransfers,
    )..where((t) => t.id.equals(id))).getSingle();
    return row.syncUuid;
  }

  /// Points everything else at [target]. Returns the sync ids per table.
  Future<Map<String, List<String>>> _repoint(
    ExerciseCatalogData own,
    ExerciseCatalogData target,
  ) async {
    final moved = <String, List<String>>{};
    for (final table in _references) {
      final rows = await _db
          .customSelect(
            'SELECT sync_uuid AS u FROM $table '
            'WHERE exercise_id = ? AND sync_uuid IS NOT NULL',
            variables: [Variable<int>(own.id)],
          )
          .get();
      if (rows.isEmpty) continue;
      moved[table] = [for (final row in rows) row.read<String>('u')];
      await _setExercise(table, moved[table]!, from: own.id, to: target.id);
    }
    return moved;
  }

  Future<void> _setExercise(
    String table,
    List<String> ids, {
    required int from,
    required int to,
  }) => _db.customUpdate(
    'UPDATE $table SET exercise_id = ? WHERE exercise_id = ? '
    'AND sync_uuid IN (${List.filled(ids.length, '?').join(', ')})',
    variables: [
      Variable<int>(to),
      Variable<int>(from),
      for (final id in ids) Variable<String>(id),
    ],
    updates: {
      for (final info in _db.allTables)
        if (info.actualTableName == table) info,
    },
  );

  /// The member says these are two exercises: never suggested again.
  Future<void> keepSeparate(ExerciseCatalogData own) => MergedExercises.save(
    _prefs,
    MergedExercise(ownId: own.syncUuid!, name: own.name),
  );

  /// Puts the history, templates and the exercise itself back.
  ///
  /// Throws a [StateError] when a moved workout was edited since; nothing
  /// changes then.
  Future<void> undo(MergedExercise merged) async {
    await _db.transaction(() async {
      final own = await (_db.select(
        _db.exerciseCatalog,
      )..where((t) => t.syncUuid.equals(merged.ownId))).getSingleOrNull();
      final target = await (_db.select(
        _db.exerciseCatalog,
      )..where((t) => t.slug.equals(merged.slug!))).getSingleOrNull();
      if (own == null || target == null) {
        throw StateError('This exercise is not on this phone yet.');
      }
      if (merged.transfer case final uuid?) {
        final transfer = await (_db.select(
          _db.exerciseHistoryTransfers,
        )..where((t) => t.syncUuid.equals(uuid))).getSingleOrNull();
        if (transfer == null) {
          throw StateError('Its workouts are not on this phone yet.');
        }
        await _history.undo(transfer.id);
      }
      for (final MapEntry(key: table, value: ids) in merged.moved.entries) {
        if (!_references.contains(table) || ids.isEmpty) continue;
        await _setExercise(table, ids, from: target.id, to: own.id);
      }
    });
    await MergedExercises.remove(_prefs, merged.ownId);
  }

  Future<int> _count(String table, String parent, int exerciseId) async =>
      (await _db
              .customSelect(
                'SELECT COUNT(DISTINCT $parent) AS c FROM $table '
                'WHERE exercise_id = ? AND deleted_at IS NULL',
                variables: [Variable<int>(exerciseId)],
              )
              .getSingle())
          .read<int>('c');
}
