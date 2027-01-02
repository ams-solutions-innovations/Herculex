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
            orderIndex: ((await exercises()).lastOrNull?.orderIndex ?? -1) + 1,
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

/// Warm-ups and the tails of drop and down sets are not sets of their own.
bool _isWorkingSet(bool isWarmup, String setType) =>
    !isWarmup && setType != 'drop' && setType != 'down_sets';

/// The phone's side of "Keep in routine": compares the workout as it stands
/// with what the routine plans. The watch's rule, so both ask about the same
/// things: what was added counts whether or not it is logged yet, and nothing
/// is ever removed.
Future<PendingRoutineKeep?> _pendingRoutineKeep(
  AppDatabase db,
  TemplatesRepository templates,
  int sessionId,
) async {
  final templateId = await WorkoutReportJournal(
    db,
    const SystemClock(),
  ).templateIdOf(sessionId);
  if (templateId == null) return null;
  final template =
      await (db.select(db.workoutTemplates)
            ..where((t) => t.id.equals(templateId) & t.deletedAt.isNull()))
          .getSingleOrNull();
  if (template == null) return null;

  final planned = <int, int>{};
  for (final row
      in await (db.select(db.templateExercises)..where(
            (t) => t.templateId.equals(templateId) & t.deletedAt.isNull(),
          ))
          .get()) {
    final templateSets = await templates.getTemplateSets(row.id);
    final count = templateSets.isEmpty
        ? row.targetSets
        : templateSets
              .where((s) => _isWorkingSet(s.isWarmup, s.setType))
              .length;
    planned.update(row.exerciseId, (n) => n + count, ifAbsent: () => count);
  }

  final performed = <int, List<SetEntryData>>{};
  final variants = <int, String?>{};
  for (final row
      in await (db.select(db.workoutExercises)
            ..where((t) => t.sessionId.equals(sessionId) & t.deletedAt.isNull())
            ..orderBy([(t) => OrderingTerm(expression: t.orderIndex)]))
          .get()) {
    final sets =
        await (db.select(db.setEntries)
              ..where(
                (s) =>
                    s.workoutExerciseId.equals(row.id) & s.deletedAt.isNull(),
              )
              ..orderBy([(s) => OrderingTerm(expression: s.setIndex)]))
            .get();
    performed.putIfAbsent(row.exerciseId, () => []).addAll(sets);
    variants[row.exerciseId] = row.equipmentVariant;
  }

  // A swap swapped again ends where the last one went.
  final swaps = <int, int>{};
  for (final event
      in await (db.select(db.workoutReportEvents)
            ..where(
              (e) =>
                  e.sessionId.equals(sessionId) & e.kind.equals('substitute'),
            )
            ..orderBy([(e) => OrderingTerm(expression: e.id)]))
          .get()) {
    final detail = jsonDecode(event.detailJson) as Map;
    final from = detail['exerciseId'] as int?;
    final to = detail['newExerciseId'] as int?;
    if (from == null || to == null) continue;
    final first = swaps.entries.where((s) => s.value == from).firstOrNull?.key;
    swaps[first ?? from] = to;
  }

  final swapped = <KeptSwap>[
    for (final MapEntry(key: from, value: to) in swaps.entries)
      if (planned.containsKey(from) &&
          !planned.containsKey(to) &&
          !performed.containsKey(from) &&
          performed.containsKey(to))
        KeptSwap(from: from, to: to, equipmentVariant: variants[to]),
  ];
  final target = {
    ...planned,
    for (final swap in swapped) swap.to: planned[swap.from]!,
  };
  int working(List<SetEntryData> sets) =>
      sets.where((s) => _isWorkingSet(s.isWarmup, s.setType)).length;
  final extraSets = <int, int>{
    for (final MapEntry(key: id, value: sets) in performed.entries)
      if (target[id] case final count? when working(sets) > count)
        id: working(sets) - count,
  };
  final added = <KeptExercise>[
    for (final MapEntry(key: id, value: sets) in performed.entries)
      if (!target.containsKey(id))
        KeptExercise(
          exerciseId: id,
          equipmentVariant: variants[id],
          sets: [
            for (final set in sets)
              KeptSet(
                weightKg: set.weightKg,
                reps: set.reps,
                setType: set.setType,
                isWarmup: set.isWarmup,
              ),
          ],
        ),
  ];
  final keep = RoutineKeep(
    added: added,
    swapped: swapped,
    extraSets: extraSets,
  );
  if (keep.isEmpty) return null;

  final ids = {
    ...extraSets.keys,
    ...added.map((e) => e.exerciseId),
    ...swapped.map((s) => s.to),
  };
  final catalog = await (db.select(
    db.exerciseCatalog,
  )..where((e) => e.id.isIn(ids))).get();
  return PendingRoutineKeep(
    templateId: templateId,
    templateName: template.name,
    keep: keep,
    names: {for (final e in catalog) e.id: e.name},
  );
}
