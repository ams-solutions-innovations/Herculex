part of '../templates_repository.dart';

Future<int> _saveSessionAsTemplate(
  AppDatabase db,
  int sessionId,
  String templateName, {
  String? icon,
}) async {
  final session = await (db.select(
    db.workoutSessions,
  )..where((t) => t.id.equals(sessionId))).getSingleOrNull();

  if (session == null) throw Exception('Session not found');

  final exercises =
      await (db.select(db.workoutExercises)
            ..where((t) => t.sessionId.equals(sessionId))
            ..orderBy([(t) => OrderingTerm(expression: t.orderIndex)]))
          .get();
  final exerciseIds = [for (final we in exercises) we.exerciseId];
  final catalogs = exerciseIds.isEmpty
      ? const <ExerciseCatalogData>[]
      : await (db.select(
          db.exerciseCatalog,
        )..where((t) => t.id.isIn(exerciseIds))).get();
  final resolvedIcon = WorkoutIconGenerator.resolveTemplateIcon(
    storedIcon: icon ?? session.icon,
    templateName: templateName,
    exercises: catalogs,
  );

  return db.transaction(() async {
    final templateId = await db
        .into(db.workoutTemplates)
        .insert(
          WorkoutTemplatesCompanion.insert(
            name: templateName,
            notes: session.notes != null
                ? Value(session.notes)
                : const Value.absent(),
            icon: Value(resolvedIcon),
          ),
        );

    for (final we in exercises) {
      final sets =
          await (db.select(db.setEntries)
                ..where((t) => t.workoutExerciseId.equals(we.id))
                ..orderBy([(t) => OrderingTerm(expression: t.setIndex)]))
              .get();

      final teId = await db
          .into(db.templateExercises)
          .insert(
            TemplateExercisesCompanion.insert(
              templateId: templateId,
              exerciseId: we.exerciseId,
              orderIndex: we.orderIndex,
              targetSets: Value(sets.length),
              supersetGroup: Value(we.supersetGroup),
              targetRestSeconds: Value(we.targetRestSeconds),
            ),
          );

      for (var i = 0; i < sets.length; i++) {
        final s = sets[i];
        final isAmrapSet = s.plannedIntent == 'amrap';
        final savedMeta = TemplatesRepository.encodeSetMeta(
          equipmentVariant: we.equipmentVariant,
          plannedIntent: isAmrapSet ? 'amrap' : null,
        );
        await db
            .into(db.templateSets)
            .insert(
              TemplateSetsCompanion.insert(
                templateExerciseId: teId,
                setOrder: i + 1,
                setType: Value(s.setType),
                setTypeMetaJson: Value(savedMeta),
                targetReps: Value(isAmrapSet ? null : s.reps),
                targetWeightKg: Value(
                  we.equipmentVariant == 'bodyweight' ? null : s.weightKg,
                ),
                isWarmup: Value(s.isWarmup),
              ),
            );
      }
    }
    return templateId;
  });
}
