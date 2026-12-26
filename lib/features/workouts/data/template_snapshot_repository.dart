import 'package:drift/drift.dart';
import 'package:herculex/data/local/database.dart';

/// A template as it stood at one moment, with its exercises and sets.
class TemplateSnapshot {
  const TemplateSnapshot({
    required this.template,
    required this.exercises,
    required this.sets,
  });

  final WorkoutTemplateData template;
  final List<TemplateExerciseData> exercises;
  final List<TemplateSetData> sets;

  /// True when both hold the same template. Sync stamps and the last use are
  /// not something the user edits, so they do not count.
  bool hasSameContentAs(TemplateSnapshot other) =>
      _content(template) == _content(other.template) &&
      _sameRows(exercises, other.exercises) &&
      _sameRows(sets, other.sets);

  static bool _sameRows(List<DataClass> a, List<DataClass> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (_content(a[i]) != _content(b[i])) return false;
    }
    return true;
  }

  static const _notEdited = {
    'syncUuid',
    'updatedAt',
    'syncedAt',
    'deletedAt',
    'lastUsedAt',
  };

  static String _content(DataClass row) =>
      (row.toJson()..removeWhere((key, _) => _notEdited.contains(key)))
          .toString();
}

/// Lets the template editor take its changes back. The editor writes every
/// change at once, so discarding means returning to what was there before.
class TemplateSnapshotRepository {
  TemplateSnapshotRepository(this._db);

  final AppDatabase _db;

  Future<TemplateSnapshot> take(int templateId) async =>
      (await _read(templateId))!;

  /// Null once the template is deleted.
  Future<TemplateSnapshot?> _read(int templateId) => _db.transaction(() async {
    final template = await (_db.select(
      _db.workoutTemplates,
    )..where((t) => t.id.equals(templateId))).getSingleOrNull();
    if (template == null) return null;
    final exercises =
        await (_db.select(_db.templateExercises)
              ..where((t) => t.templateId.equals(templateId))
              ..orderBy([(t) => OrderingTerm(expression: t.id)]))
            .get();
    final sets =
        await (_db.select(_db.templateSets)
              ..where(
                (t) => t.templateExerciseId.isIn([
                  for (final e in exercises) e.id,
                ]),
              )
              ..orderBy([(t) => OrderingTerm(expression: t.id)]))
            .get();
    return TemplateSnapshot(
      template: template,
      exercises: exercises,
      sets: sets,
    );
  });

  /// The template after each change to it.
  Stream<TemplateSnapshot> changes(int templateId) => _db
      .tableUpdates(
        TableUpdateQuery.onAllTables([
          _db.workoutTemplates,
          _db.templateExercises,
          _db.templateSets,
        ]),
      )
      .asyncMap((_) => _read(templateId))
      .where((snapshot) => snapshot != null)
      .cast<TemplateSnapshot>();

  /// Puts the template back to [before]. A removed row returns under its old
  /// id, but as a new row for sync: its deletion is already on the way.
  Future<void> restore(TemplateSnapshot before) => _db.transaction(() async {
    final now = await take(before.template.id);
    final exerciseIds = {for (final e in before.exercises) e.id};
    final setIds = {for (final s in before.sets) s.id};
    await (_db.delete(_db.templateSets)..where(
          (t) => t.id.isIn([
            for (final s in now.sets)
              if (!setIds.contains(s.id)) s.id,
          ]),
        ))
        .go();
    await (_db.delete(_db.templateExercises)..where(
          (t) => t.id.isIn([
            for (final e in now.exercises)
              if (!exerciseIds.contains(e.id)) e.id,
          ]),
        ))
        .go();

    final keptExercises = {for (final e in now.exercises) e.id};
    for (final exercise in before.exercises) {
      final row = exercise
          .toCompanion(false)
          .copyWith(
            syncUuid: const Value.absent(),
            updatedAt: const Value.absent(),
            syncedAt: const Value.absent(),
            deletedAt: const Value.absent(),
          );
      if (keptExercises.contains(exercise.id)) {
        await (_db.update(
          _db.templateExercises,
        )..where((t) => t.id.equals(exercise.id))).write(row);
      } else {
        await _db.into(_db.templateExercises).insert(row);
      }
    }

    final keptSets = {for (final s in now.sets) s.id};
    for (final set in before.sets) {
      final row = set
          .toCompanion(false)
          .copyWith(
            syncUuid: const Value.absent(),
            updatedAt: const Value.absent(),
            syncedAt: const Value.absent(),
            deletedAt: const Value.absent(),
          );
      if (keptSets.contains(set.id)) {
        await (_db.update(
          _db.templateSets,
        )..where((t) => t.id.equals(set.id))).write(row);
      } else {
        await _db.into(_db.templateSets).insert(row);
      }
    }

    final template = before.template;
    await (_db.update(
      _db.workoutTemplates,
    )..where((t) => t.id.equals(template.id))).write(
      WorkoutTemplatesCompanion(
        name: Value(template.name),
        notes: Value(template.notes),
        icon: Value(template.icon),
        folderId: Value(template.folderId),
      ),
    );
  });
}
