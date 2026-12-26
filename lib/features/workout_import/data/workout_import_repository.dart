import 'package:drift/drift.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/workout_import/domain/health_workout.dart';
import 'package:herculex/features/workout_import/domain/import_exercise_resolver.dart';
import 'package:herculex/features/workout_import/domain/import_log_entry.dart';
import 'package:herculex/features/workout_import/domain/imported_workout.dart';
import 'package:herculex/features/workout_import/domain/replace_review.dart';
import 'package:herculex/features/workouts/data/merged_exercises.dart';
import 'package:herculex/features/workouts/data/workouts_repository.dart';
import 'package:herculex/features/workouts/domain/workout_icon_generator.dart';
import 'package:uuid/uuid.dart';
import 'package:herculex/features/workouts/domain/watch_exercise_resolver.dart'
    show ResolvableExercise;

/// How far apart two exports of one app may put the start and end of the same
/// workout. Wide enough for re-saved or rounded times, far under the gap
/// between two real workouts.
const importDuplicateTolerance = Duration(seconds: 60);

/// How long a workout that was never finished still counts as running.
const _runningSessionLimit = Duration(hours: 12);

/// What [WorkoutImportRepository.importWorkouts] did.
class ImportOutcome {
  final int workouts;
  final int sets;
  final int skipped;
  final List<String> createdExercises;
  final List<String> sessionUuids;

  const ImportOutcome({
    required this.workouts,
    required this.sets,
    required this.skipped,
    required this.createdExercises,
    required this.sessionUuids,
  });
}

/// Writes imported workouts as finished Herculex sessions.
///
/// Imports are quiet on purpose: none of what finishing a live workout does
/// (Health and calendar export, watch sync, workout report, notifications)
/// happens here, so importing two years of history fires nothing. The sets
/// land in the same tables as logged ones, so PRs, e1RM and progress charts
/// include them with no special casing.
class WorkoutImportRepository {
  final AppDatabase _db;
  final WorkoutsRepository _workouts;

  WorkoutImportRepository(
    this._db,
    this._workouts, {
    MergedExercises merged = const MergedExercises({}),
  }) : _merged = merged;

  final MergedExercises _merged;

  /// Deterministic per source workout, so a second import of the same export
  /// finds the sessions the first one created.
  static String sessionUuidFor(ImportSource source, ImportedWorkout workout) =>
      const Uuid().v5(
        Namespace.url.value,
        'herculex:import:${workout.sourceKey(source)}',
      );

  Future<ImportPreview> preview(
    ImportSource source,
    List<ImportedWorkout> workouts,
  ) async {
    final plan = await _plan(source, workouts);
    final fresh = plan.fresh;
    return ImportPreview(
      newWorkouts: fresh.length,
      newSets: fresh.fold(0, (sum, w) => sum + w.setCount),
      alreadyImported: plan.alreadyImported,
      overlapping: plan.overlapping,
      firstWorkout: fresh.isEmpty ? null : fresh.first.startedAt,
      lastWorkout: fresh.isEmpty ? null : fresh.last.startedAt,
      fresh: List.unmodifiable(fresh),
      replacePairs: await _replacePairs(source, fresh),
    );
  }

  /// Writes the workouts [preview] listed.
  ///
  /// [choices] says, per replaceable health summary (keyed by its session
  /// id), whether to replace it, keep both or skip. A summary without a
  /// choice is replaced. Nothing is deleted or written before this call.
  Future<ImportOutcome> importWorkouts(
    ImportSource source,
    List<ImportedWorkout> workouts, {
    Map<int, ReplaceChoice> choices = const {},
  }) async {
    final plan = await _plan(source, workouts);
    final resolution = resolveReplacements(
      fresh: plan.fresh,
      pairs: await _replacePairs(source, plan.fresh),
      choices: choices,
    );
    final toImport = resolution.toImport;
    final created = <String>[];
    final resolved = await resolveExercises(source, [
      for (final workout in toImport) ...workout.exercises,
    ], created);

    final uuids = <String>[];
    var sets = 0;
    await _db.transaction(() async {
      for (final id in resolution.sessionsToDelete) {
        await _workouts.deleteSession(id);
      }
      for (final workout in toImport) {
        final uuid = sessionUuidFor(source, workout);
        sets += await _insertWorkout(source, workout, uuid, resolved);
        uuids.add(uuid);
      }
    });
    return ImportOutcome(
      workouts: uuids.length,
      sets: sets,
      skipped:
          plan.alreadyImported + plan.overlapping + resolution.skippedWorkouts,
      createdExercises: List.unmodifiable(created),
      sessionUuids: List.unmodifiable(uuids),
    );
  }

  /// Matches every exercise title in [exercises] to a catalog row, keyed by the
  /// lower-cased title. A title with no match becomes a custom exercise,
  /// created here through the path the exercise editor uses and named in
  /// [created]. Called before any bulk transaction, since it writes.
  Future<Map<String, MatchedExercise>> resolveExercises(
    ImportSource source,
    List<ImportedExercise> exercises,
    List<String> created,
  ) async {
    final resolver = ImportExerciseResolver(await catalog());
    final resolved = <String, MatchedExercise>{};
    for (final exercise in exercises) {
      final key = exercise.title.trim().toLowerCase();
      if (resolved.containsKey(key)) continue;
      final allSets = [
        for (final e in exercises)
          if (e.title.trim().toLowerCase() == key) ...e.sets,
      ];
      switch (resolver.resolve(source, exercise.title, allSets)) {
        case final MatchedExercise match:
          resolved[key] = match;
        case final NewCustomExercise spec:
          final row = await _workouts.createCustomExercise(
            name: spec.name,
            primaryMuscles: spec.primaryMuscles,
            equipment: spec.equipment,
            modality: spec.modality,
            loggingMetric: spec.loggingMetric,
            category: spec.category,
            movementPattern: spec.movementPattern,
          );
          resolved[key] = MatchedExercise(row.id);
          created.add(spec.name);
      }
    }
    return resolved;
  }

  /// Deletes the sessions an import created. Returns how many were found;
  /// ones the user already deleted by hand are simply gone.
  Future<int> undo(List<String> sessionUuids) async {
    if (sessionUuids.isEmpty) return 0;
    final rows = await (_db.select(
      _db.workoutSessions,
    )..where((s) => s.sessionUuid.isIn(sessionUuids))).get();
    for (final row in rows) {
      await _workouts.deleteSession(row.id);
    }
    return rows.length;
  }

  Future<int> _insertWorkout(
    ImportSource source,
    ImportedWorkout workout,
    String uuid,
    Map<String, MatchedExercise> resolved,
  ) async {
    final matchedIds = {
      for (final ex in workout.exercises)
        if (resolved[ex.title.trim().toLowerCase()] != null)
          resolved[ex.title.trim().toLowerCase()]!.exerciseId,
    };
    final matchedCatalogs = matchedIds.isEmpty
        ? const <ExerciseCatalogData>[]
        : await (_db.select(
            _db.exerciseCatalog,
          )..where((t) => t.id.isIn(matchedIds))).get();
    final sessionIcon = WorkoutIconGenerator.resolveSessionIcon(
      sessionName: workout.title,
      exercises: matchedCatalogs,
    );
    final sessionId = await _db
        .into(_db.workoutSessions)
        .insert(
          WorkoutSessionsCompanion.insert(
            name: Value(workout.title),
            icon: Value(sessionIcon),
            startedAt: workout.startedAt,
            endedAt: Value(workout.endedAt),
            notes: Value(_notesFor(source, workout)),
            sessionUuid: Value(uuid),
            caloriesBurned: Value(workout.caloriesKcal),
          ),
        );
    final supersetGroups = <String, int>{};
    var sets = 0;
    for (var order = 0; order < workout.exercises.length; order++) {
      final exercise = workout.exercises[order];
      final match = resolved[exercise.title.trim().toLowerCase()];
      if (match == null) continue;
      final superset = exercise.supersetId;
      final workoutExerciseId = await _db
          .into(_db.workoutExercises)
          .insert(
            WorkoutExercisesCompanion.insert(
              sessionId: sessionId,
              exerciseId: match.exerciseId,
              orderIndex: order,
              supersetGroup: Value(
                superset == null
                    ? null
                    : supersetGroups.putIfAbsent(
                        superset,
                        () => supersetGroups.length + 1,
                      ),
              ),
            ),
          );
      for (var i = 0; i < exercise.sets.length; i++) {
        final set = exercise.sets[i];
        final rpe = set.rpe;
        await _db
            .into(_db.setEntries)
            .insert(
              SetEntriesCompanion.insert(
                workoutExerciseId: workoutExerciseId,
                setIndex: i,
                weightKg: match.dropWeight ? 0 : (set.weightKg ?? 0),
                reps: set.reps ?? 0,
                rpeX10: Value(rpe == null ? null : (rpe * 10).round()),
                isWarmup: Value(set.isWarmup),
                isCompleted: const Value(true),
                completedAt: Value(workout.endedAt),
                setType: Value(set.isDropSet ? 'drop' : 'standard'),
                durationSeconds: Value(set.durationSeconds),
                distanceM: Value(set.distanceM),
              ),
            );
        sets++;
      }
    }
    return sets;
  }

  static String _notesFor(ImportSource source, ImportedWorkout workout) {
    final lines = <String>[importedNotePrefix(source)];
    final description = workout.description;
    if (description != null) lines.add(description);
    for (final exercise in workout.exercises) {
      final notes = exercise.notes;
      if (notes != null) lines.add('${exercise.title}: $notes');
    }
    return lines.join('\n');
  }

  Future<_ImportPlan> _plan(
    ImportSource source,
    List<ImportedWorkout> workouts,
  ) async {
    final all = await (_db.select(
      _db.workoutSessions,
    )..where((s) => s.deletedAt.isNull())).get();
    final existing = [
      for (final s in all)
        if (s.endedAt != null) s,
    ];
    final existingUuids = {
      for (final s in existing)
        if (s.sessionUuid != null) s.sessionUuid!,
    };
    // The id covers the title and exact times, so a workout renamed or
    // re-saved in the source app is matched by its times as well.
    final previousImports = [
      for (final s in existing)
        if (importSourceOf(s.notes) == source) s,
    ];
    // For an export with sets, only sessions logged in Herculex block: two
    // imports from different apps may overlap. A health entry is only a
    // summary, so anything already there covers it, a running workout too.
    final blocking = source.isHealth
        ? all
        : [
            for (final s in existing)
              if (importSourceOf(s.notes) == null) s,
          ];
    final fresh = <ImportedWorkout>[];
    var alreadyImported = 0;
    var overlapping = 0;
    final seen = <String>{};
    for (final workout in workouts) {
      final uuid = sessionUuidFor(source, workout);
      if (existingUuids.contains(uuid) ||
          !seen.add(uuid) ||
          previousImports.any((s) => _sameTimes(s, workout))) {
        alreadyImported++;
        continue;
      }
      final clashes = blocking.any(
        (s) =>
            s.startedAt.isBefore(workout.endedAt) &&
            workout.startedAt.isBefore(
              s.endedAt ?? s.startedAt.add(_runningSessionLimit),
            ),
      );
      if (clashes) {
        overlapping++;
        continue;
      }
      fresh.add(workout);
    }
    fresh.sort((a, b) => a.startedAt.compareTo(b.startedAt));
    return _ImportPlan(fresh, alreadyImported, overlapping);
  }

  /// Imported health summaries with nothing added to them since: no exercise
  /// and no photo. These are the ones an import may replace.
  Future<List<WorkoutSessionData>> emptyHealthSummaries() async {
    final candidates = await (_db.select(
      _db.workoutSessions,
    )..where((s) => s.endedAt.isNotNull() & s.deletedAt.isNull())).get();
    final empty = <WorkoutSessionData>[];
    for (final session in candidates) {
      if (!(importSourceOf(session.notes)?.isHealth ?? false)) continue;
      if (session.photoPath != null) continue;
      final exercises = await (_db.select(
        _db.workoutExercises,
      )..where((e) => e.sessionId.equals(session.id))).get();
      if (exercises.isEmpty) empty.add(session);
    }
    return empty;
  }

  /// Empty health summaries that [fresh] describes in full: mostly the same
  /// time. Empty for a health import.
  Future<List<WorkoutSessionData>> _replacedSummaries(
    ImportSource source,
    List<ImportedWorkout> fresh,
  ) async {
    if (source.isHealth || fresh.isEmpty) return const [];
    return [
      for (final session in await emptyHealthSummaries())
        if (fresh.any(
          (w) =>
              overlapShare(
                session.startedAt,
                session.endedAt!,
                w.startedAt,
                w.endedAt,
              ) >=
              0.5,
        ))
          session,
    ];
  }

  Future<List<ReplacePair>> _replacePairs(
    ImportSource source,
    List<ImportedWorkout> fresh,
  ) async => pairReplacements([
    for (final session in await _replacedSummaries(source, fresh))
      HealthSummary(
        sessionId: session.id,
        title: session.name ?? 'Workout',
        startedAt: session.startedAt,
        endedAt: session.endedAt!,
        caloriesKcal: session.caloriesBurned,
      ),
  ], fresh);

  static bool _sameTimes(WorkoutSessionData session, ImportedWorkout workout) =>
      session.startedAt.difference(workout.startedAt).abs() <=
          importDuplicateTolerance &&
      session.endedAt!.difference(workout.endedAt).abs() <=
          importDuplicateTolerance;

  /// Every exercise a title can resolve to, with its aliases.
  ///
  /// An exercise folded into a catalogue one is left out, and its name leads
  /// to that one.
  Future<List<ResolvableExercise>> catalog() async {
    final rows = await (_db.select(
      _db.exerciseCatalog,
    )..where((e) => e.deletedAt.isNull())).get();
    final aliasRows = await _db.select(_db.exerciseAliases).get();
    final aliasesById = <int, List<String>>{};
    for (final row in aliasRows) {
      (aliasesById[row.exerciseId] ??= []).add(row.alias);
    }
    final oldNames = <String, List<String>>{};
    for (final merged in _merged.merged) {
      (oldNames[merged.slug!] ??= []).add(merged.name);
    }
    return [
      for (final row in rows)
        if (!_merged.isHidden(row.syncUuid))
          ResolvableExercise(
            id: row.id,
            slug: row.slug,
            name: row.name,
            ownNames: oldNames[row.slug] ?? const [],
            aliases: [
              ...?aliasesById[row.id],
              ...WorkoutsRepository.splitAka(row.aka),
            ],
          ),
    ];
  }
}

class _ImportPlan {
  final List<ImportedWorkout> fresh;
  final int alreadyImported;
  final int overlapping;
  const _ImportPlan(this.fresh, this.alreadyImported, this.overlapping);
}
