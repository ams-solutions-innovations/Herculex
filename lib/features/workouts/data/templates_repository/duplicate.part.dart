part of '../templates_repository.dart';

extension DuplicateTemplate on TemplatesRepository {
  /// A second, independent copy of a template: exercises, supersets, rests and
  /// every set. Changing one leaves the other alone.
  Future<WorkoutTemplateData> duplicateTemplate(int id) =>
      _db.transaction(() async {
        final source = await template(id);
        final names = (await _db.select(_db.workoutTemplates).get())
            .map((t) => t.name)
            .toSet();
        final base = '${source.name} copy';
        var name = base;
        for (var n = 2; names.contains(name); n++) {
          name = '$base $n';
        }
        final copy = await createTemplate(
          name: name,
          notes: source.notes,
          icon: source.icon,
          folderId: source.folderId,
        );
        for (final exercise in await watchTemplateExercises(id).first) {
          final exerciseId = await _db
              .into(_db.templateExercises)
              .insert(
                TemplateExercisesCompanion.insert(
                  templateId: copy.id,
                  exerciseId: exercise.exerciseId,
                  orderIndex: exercise.orderIndex,
                  targetSets: Value(exercise.targetSets),
                  targetRepsMin: Value(exercise.targetRepsMin),
                  targetRepsMax: Value(exercise.targetRepsMax),
                  targetRestSeconds: Value(exercise.targetRestSeconds),
                  supersetGroup: Value(exercise.supersetGroup),
                ),
              );
          for (final set in await watchTemplateSets(exercise.id).first) {
            await _db
                .into(_db.templateSets)
                .insert(
                  TemplateSetsCompanion.insert(
                    templateExerciseId: exerciseId,
                    setOrder: set.setOrder,
                    setType: Value(set.setType),
                    setTypeMetaJson: Value(set.setTypeMetaJson),
                    targetReps: Value(set.targetReps),
                    targetRepsMin: Value(set.targetRepsMin),
                    targetRepsMax: Value(set.targetRepsMax),
                    targetWeightKg: Value(set.targetWeightKg),
                    isWarmup: Value(set.isWarmup),
                  ),
                );
          }
        }
        return copy;
      });
}
