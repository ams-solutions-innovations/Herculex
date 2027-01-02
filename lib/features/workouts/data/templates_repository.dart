import 'dart:convert';
import 'dart:math' as math;

import 'package:drift/drift.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/workout_report/data/workout_report_journal.dart';
import 'package:herculex/features/workouts/data/planned_session_resolver.dart';
import 'package:herculex/features/workouts/domain/calisthenics_set_plan.dart';
import 'package:herculex/features/workouts/domain/routine_keep.dart';
import 'package:herculex/features/workouts/domain/set_prescription_metadata.dart';
import 'package:herculex/features/workouts/domain/workout_icon_generator.dart';
import 'package:uuid/uuid.dart';

part 'templates_repository/duplicate.part.dart';
part 'templates_repository/session_export.part.dart';
part 'templates_repository/session_merge.part.dart';

class TemplatesRepository {
  static const archiveFolderName = 'Archive';
  static const archiveFolderEmoji = '📦';

  static bool isArchiveFolder(WorkoutFolderData folder) =>
      folder.name.trim().toLowerCase() == archiveFolderName.toLowerCase();

  final AppDatabase _db;
  TemplatesRepository(this._db);

  // ── Folders ────────────────────────────────────────────────────────────

  Future<WorkoutFolderData> ensureArchiveFolder() async {
    final existing = await _db.select(_db.workoutFolders).get();
    for (final folder in existing) {
      if (isArchiveFolder(folder)) return folder;
    }
    return createFolder(name: archiveFolderName, emoji: archiveFolderEmoji);
  }

  Stream<List<WorkoutFolderData>> watchFolders() async* {
    await ensureArchiveFolder();
    yield* (_db.select(
      _db.workoutFolders,
    )..orderBy([(t) => OrderingTerm(expression: t.name)])).watch();
  }

  Future<WorkoutFolderData> createFolder({
    required String name,
    String emoji = '💪',
  }) async {
    final id = await _db
        .into(_db.workoutFolders)
        .insert(
          WorkoutFoldersCompanion.insert(name: name, emoji: Value(emoji)),
        );
    return (_db.select(
      _db.workoutFolders,
    )..where((t) => t.id.equals(id))).getSingle();
  }

  Future<void> renameFolder(
    int id, {
    required String name,
    required String emoji,
  }) => (_db.update(_db.workoutFolders)..where((t) => t.id.equals(id))).write(
    WorkoutFoldersCompanion(name: Value(name), emoji: Value(emoji)),
  );

  Future<void> deleteFolder(int id) => _db.transaction(() async {
    final folder = await (_db.select(
      _db.workoutFolders,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    if (folder != null && isArchiveFolder(folder)) return;
    await (_db.update(_db.workoutTemplates)
          ..where((t) => t.folderId.equals(id)))
        .write(const WorkoutTemplatesCompanion(folderId: Value(null)));
    await (_db.delete(_db.workoutFolders)..where((t) => t.id.equals(id))).go();
  });

  // ── Templates ──────────────────────────────────────────────────────────

  /// All templates, optionally filtered by folder. Pass null to get unfiled ones,
  /// pass -1 to get all.
  Stream<List<WorkoutTemplateData>> watchTemplates({int? folderId}) {
    final q = _db.select(_db.workoutTemplates)
      ..orderBy([(t) => OrderingTerm(expression: t.name)]);
    if (folderId == null) {
      q.where((t) => t.folderId.isNull());
    } else if (folderId != -1) {
      q.where((t) => t.folderId.equals(folderId));
    }
    return q.watch();
  }

  Future<WorkoutTemplateData> createTemplate({
    required String name,
    String? notes,
    String? icon,
    int? folderId,
  }) async {
    final id = await _db
        .into(_db.workoutTemplates)
        .insert(
          WorkoutTemplatesCompanion.insert(
            name: name,
            notes: Value(notes),
            icon: Value(
              WorkoutIconGenerator.resolveTemplateIcon(
                storedIcon: icon,
                templateName: name,
              ),
            ),
            folderId: Value(folderId),
          ),
        );
    return (_db.select(
      _db.workoutTemplates,
    )..where((t) => t.id.equals(id))).getSingle();
  }

  Future<WorkoutTemplateData> template(int id) => (_db.select(
    _db.workoutTemplates,
  )..where((t) => t.id.equals(id))).getSingle();

  /// Copies a resolved plan (a program day's inline prescription) into a new
  /// editable template, set by set — warmups, set types, rep ranges and
  /// target loads included. Used when the user edits a scheduled workout that
  /// has no template of its own yet.
  Future<WorkoutTemplateData> createFromPlannedSession(
    PlannedSessionSnapshot plan, {
    String? name,
    String? icon,
  }) {
    return _db.transaction(() async {
      final template = await createTemplate(
        name: name ?? plan.name,
        icon: icon ?? plan.icon,
      );
      for (final (index, exercise) in plan.exercises.indexed) {
        final working = exercise.sets.where((s) => !s.isWarmup).toList();
        final first = working.isNotEmpty ? working.first : null;
        final templateExerciseId = await _db
            .into(_db.templateExercises)
            .insert(
              TemplateExercisesCompanion.insert(
                templateId: template.id,
                exerciseId: exercise.exerciseId,
                orderIndex: index,
                targetSets: Value(exercise.sets.length),
                targetRepsMin: Value(first?.repsMin),
                targetRepsMax: Value(first?.repsMax),
                targetRestSeconds: Value(exercise.restSeconds),
                supersetGroup: Value(exercise.supersetGroup),
              ),
            );
        for (final (setIndex, set) in exercise.sets.indexed) {
          await _db
              .into(_db.templateSets)
              .insert(
                TemplateSetsCompanion.insert(
                  templateExerciseId: templateExerciseId,
                  setOrder: setIndex + 1,
                  setType: Value(set.setType),
                  setTypeMetaJson: Value(
                    SetPrescriptionMetadata.encode(set.setTypeMetaJson, {
                      'rpeX10': set.rpeX10,
                      'rir': set.rir,
                      'percentOf1Rm': set.percentOf1Rm,
                      'intent': set.intent,
                      'equipmentVariant': exercise.equipmentVariant,
                      'trainingMethod': exercise.trainingMethod,
                    }),
                  ),
                  targetReps: Value(set.repsMin),
                  targetRepsMin: Value(set.repsMin),
                  targetRepsMax: Value(set.repsMax),
                  targetWeightKg: Value(set.weightKg),
                  isWarmup: Value(set.isWarmup),
                ),
              );
        }
      }
      return template;
    });
  }

  Future<void> updateTemplate(
    int id, {
    String? name,
    String? notes,
    String? icon,
    int? folderId,
    bool clearNotes = false,
    bool clearFolder = false,
  }) => (_db.update(_db.workoutTemplates)..where((t) => t.id.equals(id))).write(
    WorkoutTemplatesCompanion(
      name: name != null ? Value(name) : const Value.absent(),
      notes: clearNotes
          ? const Value(null)
          : (notes != null ? Value(notes) : const Value.absent()),
      icon: icon != null
          ? Value(WorkoutIconGenerator.normalizeIcon(icon))
          : const Value.absent(),
      folderId: clearFolder
          ? const Value(null)
          : (folderId != null ? Value(folderId) : const Value.absent()),
    ),
  );

  Future<void> deleteTemplate(int id) => _db.transaction(() async {
    final exerciseIds = (await (_db.select(
      _db.templateExercises,
    )..where((t) => t.templateId.equals(id))).get()).map((e) => e.id).toList();

    if (exerciseIds.isNotEmpty) {
      await (_db.delete(
        _db.templateSets,
      )..where((t) => t.templateExerciseId.isIn(exerciseIds))).go();
    }
    await (_db.delete(
      _db.templateExercises,
    )..where((t) => t.templateId.equals(id))).go();
    await (_db.update(_db.programDays)..where((t) => t.templateId.equals(id)))
        .write(const ProgramDaysCompanion(templateId: Value(null)));
    await (_db.update(
      _db.scheduledWorkouts,
    )..where((t) => t.templateIdOverride.equals(id))).write(
      const ScheduledWorkoutsCompanion(templateIdOverride: Value(null)),
    );
    await (_db.delete(
      _db.workoutTemplates,
    )..where((t) => t.id.equals(id))).go();
  });

  Future<void> markUsed(int templateId) =>
      (_db.update(_db.workoutTemplates)..where((t) => t.id.equals(templateId)))
          .write(WorkoutTemplatesCompanion(lastUsedAt: Value(DateTime.now())));

  // ── Template exercises & sets ──────────────────────────────────────────

  Stream<List<TemplateExerciseData>> watchTemplateExercises(int templateId) =>
      (_db.select(_db.templateExercises)
            ..where((t) => t.templateId.equals(templateId))
            ..orderBy([(t) => OrderingTerm(expression: t.orderIndex)]))
          .watch();

  Stream<List<TemplateSetData>> watchTemplateSets(int templateExerciseId) =>
      (_db.select(_db.templateSets)
            ..where((t) => t.templateExerciseId.equals(templateExerciseId))
            ..orderBy([(t) => OrderingTerm(expression: t.setOrder)]))
          .watch();

  Future<List<TemplateSetData>> getTemplateSets(int templateExerciseId) async {
    final sets =
        await (_db.select(_db.templateSets)
              ..where((t) => t.templateExerciseId.equals(templateExerciseId))
              ..orderBy([(t) => OrderingTerm(expression: t.setOrder)]))
            .get();
    if (sets.isNotEmpty) return sets;

    // Auto-initialize default set rows if none exist
    final te = await (_db.select(
      _db.templateExercises,
    )..where((t) => t.id.equals(templateExerciseId))).getSingleOrNull();
    if (te == null) return [];

    final count = te.targetSets > 0 ? te.targetSets : 3;
    final defaultReps = te.targetRepsMin;
    for (var i = 0; i < count; i++) {
      await _db
          .into(_db.templateSets)
          .insert(
            TemplateSetsCompanion.insert(
              templateExerciseId: templateExerciseId,
              setOrder: i + 1,
              setType: const Value('standard'),
              targetReps: Value(defaultReps),
              isWarmup: const Value(false),
            ),
          );
    }

    return (_db.select(_db.templateSets)
          ..where((t) => t.templateExerciseId.equals(templateExerciseId))
          ..orderBy([(t) => OrderingTerm(expression: t.setOrder)]))
        .get();
  }

  static String? encodeSetMeta({
    String? equipmentVariant,
    int? targetDurationSeconds,
    String? plannedIntent,
  }) {
    String? meta;
    if (equipmentVariant != null &&
        const ['band', 'bodyweight', 'weighted'].contains(equipmentVariant)) {
      meta = CalisthenicsSetPlan(
        equipmentVariant,
        targetDurationSeconds,
      ).encode();
    }
    if (plannedIntent != null || (equipmentVariant != null && meta == null)) {
      meta = SetPrescriptionMetadata.encode(meta, {
        'intent': ?plannedIntent,
        'equipmentVariant': ?equipmentVariant,
      });
    }
    return meta;
  }

  Future<int> addExerciseToTemplate({
    required int templateId,
    required int exerciseId,
    int targetSets = 3,
    int? targetRepsMin,
    int? targetRepsMax,
    int? targetRestSeconds,
    String? equipmentVariant,
    double? targetWeightKg,
    int? targetDurationSeconds,
    String? plannedIntent,
  }) async {
    final existing = await (_db.select(
      _db.templateExercises,
    )..where((t) => t.templateId.equals(templateId))).get();
    final id = await _db
        .into(_db.templateExercises)
        .insert(
          TemplateExercisesCompanion.insert(
            templateId: templateId,
            exerciseId: exerciseId,
            // Past the last one: removed exercises leave gaps in the order.
            orderIndex:
                existing.fold(-1, (m, r) => math.max(m, r.orderIndex)) + 1,
            targetSets: Value(targetSets),
            targetRepsMin: Value(targetRepsMin),
            targetRepsMax: Value(targetRepsMax),
            targetRestSeconds: Value(targetRestSeconds),
          ),
        );

    final setMetaJson = encodeSetMeta(
      equipmentVariant: equipmentVariant,
      targetDurationSeconds: targetDurationSeconds,
      plannedIntent: plannedIntent,
    );
    for (var i = 0; i < targetSets; i++) {
      await _db
          .into(_db.templateSets)
          .insert(
            TemplateSetsCompanion.insert(
              templateExerciseId: id,
              setOrder: i + 1,
              setType: const Value('standard'),
              targetReps: Value(targetRepsMin),
              targetRepsMin: Value(targetRepsMin),
              targetRepsMax: Value(targetRepsMax ?? targetRepsMin),
              targetWeightKg: Value(targetWeightKg),
              setTypeMetaJson: Value(setMetaJson),
              isWarmup: const Value(false),
            ),
          );
    }
    return id;
  }

  Future<void> addTemplateSet({
    required int templateExerciseId,
    String setType = 'standard',
    String? setTypeMetaJson,
    int? targetReps,
    double? targetWeightKg,
    bool isWarmup = false,
  }) async {
    final existing = await getTemplateSets(templateExerciseId);
    final nextOrder = existing.length + 1;
    final lastReps = existing.isNotEmpty
        ? (existing.last.targetReps ?? targetReps)
        : targetReps;
    final lastWeight = existing.isNotEmpty
        ? (existing.last.targetWeightKg ?? targetWeightKg)
        : targetWeightKg;

    await _db
        .into(_db.templateSets)
        .insert(
          TemplateSetsCompanion.insert(
            templateExerciseId: templateExerciseId,
            setOrder: nextOrder,
            setType: Value(setType),
            setTypeMetaJson: Value(setTypeMetaJson),
            targetReps: Value(lastReps),
            targetWeightKg: Value(lastWeight),
            isWarmup: Value(isWarmup),
          ),
        );

    // Keep targetSets in sync
    await (_db.update(_db.templateExercises)
          ..where((t) => t.id.equals(templateExerciseId)))
        .write(TemplateExercisesCompanion(targetSets: Value(nextOrder)));
  }

  Future<void> updateTemplateSet(
    int setId, {
    String? setType,
    String? setTypeMetaJson,
    int? targetReps,
    double? targetWeightKg,
    bool? isWarmup,
    bool clearMetaJson = false,
    bool clearWeight = false,
    bool clearReps = false,
  }) => (_db.update(_db.templateSets)..where((t) => t.id.equals(setId))).write(
    TemplateSetsCompanion(
      setType: setType != null ? Value(setType) : const Value.absent(),
      setTypeMetaJson: clearMetaJson
          ? const Value(null)
          : (setTypeMetaJson != null
                ? Value(setTypeMetaJson)
                : const Value.absent()),
      targetReps: targetReps != null || clearReps
          ? Value(targetReps)
          : const Value.absent(),
      targetWeightKg: targetWeightKg != null || clearWeight
          ? Value(targetWeightKg)
          : const Value.absent(),
      isWarmup: isWarmup != null ? Value(isWarmup) : const Value.absent(),
    ),
  );

  Future<void> deleteTemplateSet(int setId) async {
    final setRow = await (_db.select(
      _db.templateSets,
    )..where((t) => t.id.equals(setId))).getSingleOrNull();
    if (setRow == null) return;

    final teId = setRow.templateExerciseId;
    await (_db.delete(_db.templateSets)..where((t) => t.id.equals(setId))).go();

    // Re-index remaining sets
    final remaining =
        await (_db.select(_db.templateSets)
              ..where((t) => t.templateExerciseId.equals(teId))
              ..orderBy([(t) => OrderingTerm(expression: t.setOrder)]))
            .get();

    for (var i = 0; i < remaining.length; i++) {
      if (remaining[i].setOrder != i + 1) {
        await (_db.update(_db.templateSets)
              ..where((t) => t.id.equals(remaining[i].id)))
            .write(TemplateSetsCompanion(setOrder: Value(i + 1)));
      }
    }

    await (_db.update(_db.templateExercises)..where((t) => t.id.equals(teId)))
        .write(TemplateExercisesCompanion(targetSets: Value(remaining.length)));
  }

  /// Puts the template's exercises in the order of [orderedIds].
  Future<void> reorderTemplateExercises(int templateId, List<int> orderedIds) =>
      _db.transaction(() async {
        for (final (i, id) in orderedIds.indexed) {
          await (_db.update(_db.templateExercises)..where(
                (t) => t.id.equals(id) & t.templateId.equals(templateId),
              ))
              .write(TemplateExercisesCompanion(orderIndex: Value(i)));
        }
      });

  Future<void> removeExerciseFromTemplate(int templateExerciseId) =>
      _db.transaction(() async {
        await (_db.delete(
          _db.templateSets,
        )..where((t) => t.templateExerciseId.equals(templateExerciseId))).go();
        await (_db.delete(
          _db.templateExercises,
        )..where((t) => t.id.equals(templateExerciseId))).go();
      });

  /// Updates a template exercise's targets. When [targetSets] changes, the
  /// actual [TemplateSetData] rows are reconciled to match (via
  /// [addTemplateSet]/[deleteTemplateSet], which keep ordering consistent)
  /// instead of just rewriting the counter column (item 6).
  Future<void> updateTemplateExercise(
    int id, {
    int? targetSets,
    int? targetRepsMin,
    int? targetRepsMax,
    int? targetRestSeconds,
  }) async {
    if (targetSets != null) {
      final current = await getTemplateSets(id);
      final diff = targetSets - current.length;
      if (diff > 0) {
        for (var i = 0; i < diff; i++) {
          await addTemplateSet(templateExerciseId: id);
        }
      } else if (diff < 0) {
        final toRemove = current.sublist(current.length + diff);
        for (final set in toRemove) {
          await deleteTemplateSet(set.id);
        }
      }
    }
    await (_db.update(
      _db.templateExercises,
    )..where((t) => t.id.equals(id))).write(
      TemplateExercisesCompanion(
        targetSets: targetSets != null
            ? Value(targetSets)
            : const Value.absent(),
        targetRepsMin: targetRepsMin != null
            ? Value(targetRepsMin)
            : const Value.absent(),
        targetRepsMax: targetRepsMax != null
            ? Value(targetRepsMax)
            : const Value.absent(),
        targetRestSeconds: targetRestSeconds != null
            ? Value(targetRestSeconds)
            : const Value.absent(),
      ),
    );
  }

  Future<void> replaceTemplateExercise(int id, int exerciseId) =>
      (_db.update(_db.templateExercises)..where((t) => t.id.equals(id))).write(
        TemplateExercisesCompanion(exerciseId: Value(exerciseId)),
      );

  /// Starts a live workout session pre-populated from a template.
  /// Returns the new session id.
  ///
  /// Copying the template's exercises and sets into the session here is what
  /// makes the program-day template link a *live reference*: editing the
  /// template afterwards changes future sessions but can no longer reach one
  /// that has already been started.
  Future<int> startSessionFromTemplate(
    int templateId, {
    DateTime? startedAt,
    int? gymId,
    String? notes,
    double volumeFactor = 1.0,
    String? sessionUuid,
  }) async {
    final resolver = PlannedSessionResolver(_db);
    final plan = await resolver.resolveTemplate(
      templateId,
      volumeFactor: volumeFactor,
    );
    return resolver.materialize(
      plan,
      startedAt: startedAt,
      gymId: gymId,
      notes: notes,
      sessionUuid: sessionUuid ?? const Uuid().v4(),
    );
  }

  /// Adds what a watch workout changed to its routine ("Keep in routine").
  Future<void> keepSessionChanges({
    required int templateId,
    required RoutineKeep keep,
  }) => _keepSessionChanges(_db, this, templateId, keep);

  /// What [sessionId] changed against the routine it started from, or null
  /// when it came from none or changed nothing that can be kept.
  Future<PendingRoutineKeep?> pendingRoutineKeep(int sessionId) =>
      _pendingRoutineKeep(_db, this, sessionId);

  /// Saves a completed workout session as a template.
  Future<int> saveSessionAsTemplate(
    int sessionId,
    String templateName, {
    String? icon,
  }) => _saveSessionAsTemplate(_db, sessionId, templateName, icon: icon);
}
