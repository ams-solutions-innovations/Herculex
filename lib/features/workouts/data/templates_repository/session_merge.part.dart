part of '../templates_repository.dart';

/// Applies the watch's "Keep in routine" to [templateId]: swaps in place, then
/// extra sets, then new exercises at the end. A routine deleted meanwhile is
/// left alone, and existing target weights are never rewritten.
Future<void> _keepSessionChanges(
  AppDatabase db,
  TemplatesRepository templates,
  int templateId,
  RoutineKeep keep,
) => db.transaction(() async {
  final template = await (db.select(
    db.workoutTemplates,
  )..where((t) => t.id.equals(templateId))).getSingleOrNull();
  if (template == null) return;

  Future<List<TemplateExerciseData>> exercises() =>
      (db.select(db.templateExercises)
            ..where((t) => t.templateId.equals(templateId))
            ..orderBy([(t) => OrderingTerm(expression: t.orderIndex)]))
          .get();
  Future<TemplateExerciseData?> first(int exerciseId) async =>
      (await exercises()).where((e) => e.exerciseId == exerciseId).firstOrNull;

  for (final swap in keep.swapped) {
    final row = await first(swap.from);
    if (row == null) continue;
    await templates.replaceTemplateExercise(row.id, swap.to);
    for (final set in await templates.getTemplateSets(row.id)) {
      // The old movement's load and equipment mean nothing on the new one.
      await (db.update(
        db.templateSets,
      )..where((t) => t.id.equals(set.id))).write(
        TemplateSetsCompanion(
          targetWeightKg: const Value(null),
          setTypeMetaJson: Value(
            TemplatesRepository.encodeSetMeta(
              equipmentVariant: swap.equipmentVariant,
            ),
          ),
        ),
      );
    }
  }

  for (final MapEntry(key: exerciseId, value: count)
      in keep.extraSets.entries) {
    final row = await first(exerciseId);
    if (row == null || count <= 0) continue;
    final sets = await templates.getTemplateSets(row.id);
    if (sets.isEmpty) continue;
    final last = sets.last;
    for (var i = 1; i <= count; i++) {
      await db
          .into(db.templateSets)
          .insert(
            TemplateSetsCompanion.insert(
              templateExerciseId: row.id,
              setOrder: sets.length + i,
              setType: Value(last.setType),
              setTypeMetaJson: Value(last.setTypeMetaJson),
              targetReps: Value(last.targetReps),
              targetRepsMin: Value(last.targetRepsMin),
              targetRepsMax: Value(last.targetRepsMax),
              targetWeightKg: Value(last.targetWeightKg),
              isWarmup: Value(last.isWarmup),
            ),
          );
    }
    await (db.update(
      db.templateExercises,
    )..where((t) => t.id.equals(row.id))).write(
      TemplateExercisesCompanion(targetSets: Value(sets.length + count)),
    );
  }

  for (final added in keep.added) {
    if (await first(added.exerciseId) != null) continue;
    final catalog = await (db.select(
      db.exerciseCatalog,
    )..where((t) => t.id.equals(added.exerciseId))).getSingleOrNull();
    if (catalog == null) continue;
    final rowId = await db
        .into(db.templateExercises)
        .insert(
          TemplateExercisesCompanion.insert(
            templateId: templateId,
            exerciseId: added.exerciseId,
            orderIndex: (await exercises()).length,
            targetSets: Value(added.sets.isEmpty ? 3 : added.sets.length),
            targetRestSeconds: Value(catalog.defaultRestSeconds),
          ),
        );
    final meta = TemplatesRepository.encodeSetMeta(
      equipmentVariant: added.equipmentVariant,
    );
    for (final (index, set) in added.sets.indexed) {
      await db
          .into(db.templateSets)
          .insert(
            TemplateSetsCompanion.insert(
              templateExerciseId: rowId,
              setOrder: index + 1,
              setType: Value(set.setType),
              setTypeMetaJson: Value(meta),
              targetReps: Value(set.reps > 0 ? set.reps : null),
              targetWeightKg: Value(set.weightKg > 0 ? set.weightKg : null),
              isWarmup: Value(set.isWarmup),
            ),
          );
    }
  }
});
