import 'package:drift/drift.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/workouts/domain/template_superset.dart';

/// Links template exercises into supersets. The group id is copied into the
/// workout when the template is started (`PlannedSessionResolver`).
class TemplateSupersetsRepository {
  TemplateSupersetsRepository(this._db);

  final AppDatabase _db;

  /// Links the exercise [templateExerciseId] with the one below it. False when
  /// nothing was linked, so the screen can say why.
  Future<bool> linkWithNextExercise(int templateId, int templateExerciseId) =>
      _apply(templateId, (rows) => linkWithNext(rows, templateExerciseId));

  /// Cuts the superset between [templateExerciseId] and the exercise below.
  Future<void> unlinkFromNextExercise(int templateId, int templateExerciseId) =>
      _apply(templateId, (rows) => splitAfter(rows, templateExerciseId));

  Future<bool> _apply(
    int templateId,
    Map<int, int?> Function(List<TemplateRow> rows) plan,
  ) => _db.transaction(() async {
    final rows =
        await (_db.select(_db.templateExercises)
              ..where((t) => t.templateId.equals(templateId))
              ..orderBy([(t) => OrderingTerm(expression: t.orderIndex)]))
            .get();
    final changes = plan([
      for (final r in rows) (id: r.id, group: r.supersetGroup),
    ]);
    for (final entry in changes.entries) {
      await (_db.update(_db.templateExercises)
            ..where((t) => t.id.equals(entry.key)))
          .write(TemplateExercisesCompanion(supersetGroup: Value(entry.value)));
    }
    return changes.isNotEmpty;
  });
}
