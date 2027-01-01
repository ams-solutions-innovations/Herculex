import 'dart:convert';
import 'package:collection/collection.dart';
import 'package:drift/drift.dart';
import 'package:herculex/core/storage/local_photo_store.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/core/utils/failures.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/data/local/exercise_biomechanics.dart';
import 'package:herculex/features/nutrition/data/watch_command_inbox.dart';
import 'package:herculex/features/programs/domain/schedule_status.dart';
import 'package:herculex/features/training_coaching/data/workout_behavior_repository.dart';
import 'package:herculex/features/workout_report/data/workout_report_journal.dart';
import 'package:herculex/features/workout_report/data/workout_report_repository.dart';
import 'package:herculex/features/workout_report/domain/effort_rating.dart';
import 'package:herculex/features/workouts/data/exercise_history_repository.dart';
import 'package:herculex/features/workouts/data/watch_discard_questions.dart';
import 'package:herculex/features/workouts/data/workout_energy_service.dart';
import 'package:herculex/features/workouts/domain/active_workout_notification_target.dart';
import 'package:herculex/features/workouts/domain/calisthenics_set_plan.dart';
import 'package:herculex/features/workouts/domain/equipment_variants.dart';
import 'package:herculex/features/workouts/domain/exercise_search.dart';
import 'package:herculex/features/workouts/domain/template_superset.dart';
import 'package:herculex/features/workouts/domain/workout_icon_generator.dart';
import 'package:herculex/features/workouts/domain/workout_name_generator.dart';
import 'package:uuid/uuid.dart';

class ScheduledProgramSessionInfo {
  final String? canonicalName;
  final String? icon;
  final int? programId;
  final int? programDayId;
  final int? templateId;

  const ScheduledProgramSessionInfo({
    this.canonicalName,
    this.icon,
    this.programId,
    this.programDayId,
    this.templateId,
  });

  bool get isPreparedProgram => programId != null || programDayId != null;
}

class LastPerformanceSnapshot {
  final String? equipmentVariant;
  final List<SetEntryData> sets;

  const LastPerformanceSnapshot({
    required this.equipmentVariant,
    required this.sets,
  });
}

/// Resolves a picker filter chip against an exercise. Chips match the wider
/// attribute set (mechanics, force, plane, muscle role) that free-text search
/// deliberately ignores — see [ExerciseSearchIndex] for the query path.
class _ExerciseFacetMatcher {
  final String _facet;

  _ExerciseFacetMatcher(String? category)
    : _facet = WorkoutsRepository._normalizeExerciseSearchText(category);

  static bool isMuscleFacet(String? category) =>
      muscleTargetsFor(category) != null;

  static Set<String>? muscleTargetsFor(String? category) {
    final facet = WorkoutsRepository._normalizeExerciseSearchText(category);
    return _muscleFacetGroups[facet];
  }

  /// Normalized primary & secondary muscle targets for [exercise] + [muscles],
  /// excluding `stabilizer` rows so background stabilizers (Forearms, Core,
  /// Abs, Erectors) don't pollute muscle-group filters.
  bool matches(ExerciseCatalogData exercise, List<ExerciseMuscleData> muscles) {
    if (_facet.isEmpty || _facet == 'all' || _facet == 'recent') return true;

    final muscleTargets = _muscleFacetGroups[_facet];
    if (muscleTargets != null) {
      return _matchesMuscleTargets(exercise, muscles, muscleTargets);
    }

    final exactValues = <String?>[
      exercise.category,
      exercise.primaryMuscle,
      exercise.mechanics,
      exercise.force,
      exercise.plane,
      exercise.movementPattern,
      exercise.movementPatternRaw,
      exercise.modality,
      exercise.equipment,
      for (final muscle in muscles)
        if (muscle.role != 'stabilizer') muscle.muscle,
      for (final muscle in muscles) muscle.role,
    ].map(WorkoutsRepository._normalizeExerciseSearchText).toSet();
    if (exactValues.contains(_facet)) return true;

    final document = WorkoutsRepository._searchDocument(exercise, muscles);
    return WorkoutsRepository._searchTokenGroups(
      _facet,
    ).every((group) => group.any(document.contains));
  }

  static bool _matchesMuscleTargets(
    ExerciseCatalogData exercise,
    List<ExerciseMuscleData> muscles,
    Set<String> targets,
  ) {
    final primary = WorkoutsRepository._normalizeExerciseSearchText(
      exercise.primaryMuscle,
    );
    if (targets.contains(primary)) return true;
    final coarse = WorkoutsRepository._normalizeExerciseSearchText(
      ExerciseBiomechanics.coarseMuscle(exercise.primaryMuscle),
    );
    if (coarse.isNotEmpty && targets.contains(coarse)) return true;
    for (final muscle in muscles) {
      if (muscle.role == 'stabilizer') continue;
      final normalized = WorkoutsRepository._normalizeExerciseSearchText(
        muscle.muscle,
      );
      if (targets.contains(normalized)) return true;
    }
    return false;
  }

  static const _muscleFacetGroups = <String, Set<String>>{
    'chest': {'chest'},
    'back': {'back', 'lat', 'rhomboid', 'trap', 'erector', 'lower back'},
    'lat': {'lat'},
    'leg': {
      'leg',
      'quad',
      'hamstring',
      'glute',
      'calve',
      'calf',
      'tibiali',
      'tibialis',
      'adductor',
      'abductor',
    },
    'quad': {'quad'},
    'hamstring': {'hamstring'},
    'glute': {'glute'},
    'shoulder': {'shoulder', 'front delt', 'side delt', 'rear delt'},
    'rear delt': {'rear delt'},
    'side delt': {'side delt'},
    'front delt': {'front delt'},
    'arm': {'bicep', 'brachiali', 'brachialis', 'tricep', 'forearm'},
    'bicep': {'bicep', 'brachiali', 'brachialis'},
    'tricep': {'tricep'},
    'forearm': {'forearm'},
    'core': {'core', 'abs', 'ab', 'oblique', 'hip flexor'},
    'abs': {'abs', 'ab'},
    'oblique': {'oblique'},
    'calve': {'calve', 'calf'},
    'adductor': {'adductor'},
    'abductor': {'abductor'},
    'trap': {'trap'},
  };
}

/// The whole exercise catalog with its muscle rows and a prebuilt search
/// index, loaded once and shared.
///
/// Previously every keystroke opened a fresh Drift subscription and re-read
/// the entire `exercise_muscles` table. Now the catalog streams once and
/// queries are answered in memory — 398 rows ranks in well under a frame.
class ExerciseCatalogSnapshot {
  final List<ExerciseCatalogData> exercises;
  final Map<int, List<ExerciseMuscleData>> musclesByExercise;

  final Map<int, ExerciseCatalogData> _byId;
  final ExerciseSearchIndex _index;

  ExerciseCatalogSnapshot._(
    this.exercises,
    this.musclesByExercise,
    this._byId,
    this._index,
  );

  factory ExerciseCatalogSnapshot.from(
    List<ExerciseCatalogData> exercises,
    List<ExerciseMuscleData> muscles,
  ) {
    final musclesByExercise = <int, List<ExerciseMuscleData>>{};
    for (final muscle in muscles) {
      musclesByExercise.putIfAbsent(muscle.exerciseId, () => []).add(muscle);
    }
    final byId = {for (final e in exercises) e.id: e};
    final index = ExerciseSearchIndex.build([
      for (final e in exercises)
        SearchableExercise(
          id: e.id,
          name: e.name,
          aliases: WorkoutsRepository.splitAka(e.aka),
          equipment: e.equipment,
          modality: e.modality,
          primaryMuscle: e.primaryMuscle,
          secondaryMuscles: [
            for (final m in musclesByExercise[e.id] ?? const [])
              if (m.role != 'stabilizer') m.muscle,
          ],
        ),
    ]);
    return ExerciseCatalogSnapshot._(exercises, musclesByExercise, byId, index);
  }

  /// Whether [category] filters by a target muscle/muscle group.
  static bool isMuscleCategory(String? category) =>
      _ExerciseFacetMatcher.isMuscleFacet(category);

  /// Ranks how strongly [exercise] targets [category] (`0` = sole primary,
  /// `1` = headline primary shared with another muscle, `2` = secondary
  /// primary muscle, `3` = secondary role, `4` = non-matching fallback).
  int muscleFocusRank(ExerciseCatalogData exercise, String? category) {
    final targets = _ExerciseFacetMatcher.muscleTargetsFor(category);
    if (targets == null) return 0;

    final muscles = musclesByExercise[exercise.id] ?? const [];
    final primaryHeadline = WorkoutsRepository._normalizeExerciseSearchText(
      exercise.primaryMuscle,
    );
    final coarseHeadline = WorkoutsRepository._normalizeExerciseSearchText(
      ExerciseBiomechanics.coarseMuscle(exercise.primaryMuscle),
    );
    final headlineMatches =
        targets.contains(primaryHeadline) ||
        (coarseHeadline.isNotEmpty && targets.contains(coarseHeadline));

    final primaryRows = [
      for (final m in muscles)
        if (m.role == 'primary')
          WorkoutsRepository._normalizeExerciseSearchText(m.muscle),
    ];
    final anyPrimaryMatches = primaryRows.any(targets.contains);
    final allPrimariesMatch =
        primaryRows.isEmpty || primaryRows.every(targets.contains);

    if (headlineMatches && allPrimariesMatch) return 0;
    if (headlineMatches) return 1;
    if (anyPrimaryMatches) return 2;

    for (final m in muscles) {
      if (m.role == 'stabilizer') continue;
      final normalized = WorkoutsRepository._normalizeExerciseSearchText(
        m.muscle,
      );
      if (targets.contains(normalized)) return 3;
    }
    return 4;
  }

  /// Facet chip filter, then muscle-focus or relevance ranking.
  ///
  /// When [category] is a muscle facet and [query] is empty, results are ordered
  /// from most focused on the target muscle (`0`) to least (`3`) while keeping
  /// deterministic catalog order within each tier.
  List<ExerciseCatalogData> select({
    String? query,
    String? category,
    Set<int> recentIds = const {},
  }) {
    final facet = _ExerciseFacetMatcher(category);
    final pool = exercises
        .where((e) => facet.matches(e, musclesByExercise[e.id] ?? const []))
        .toList();

    final trimmed = query?.trim() ?? '';
    if (trimmed.isEmpty) {
      if (_ExerciseFacetMatcher.isMuscleFacet(category) && pool.length > 1) {
        final orderById = {for (var i = 0; i < pool.length; i++) pool[i].id: i};
        pool.sort((a, b) {
          final byRank = muscleFocusRank(
            a,
            category,
          ).compareTo(muscleFocusRank(b, category));
          if (byRank != 0) return byRank;
          return orderById[a.id]!.compareTo(orderById[b.id]!);
        });
      }
      return pool;
    }

    final allowed = {for (final e in pool) e.id};
    final hits = _index.rank(trimmed, recentIds: recentIds);
    return [
      for (final hit in hits)
        if (allowed.contains(hit.id)) _byId[hit.id]!,
    ];
  }

  ExerciseCatalogData? find(int id) => _byId[id];
}

/// Single facade over the workout tables. UI never touches Drift directly —
/// it goes through this. Keeps queries co-located and swappable later.
class WorkoutsRepository {
  final AppDatabase _db;
  final Clock _clock;

  final Future<int> Function(WorkoutSessionData session, DateTime end)?
  calorieEstimator;

  WorkoutsRepository(this._db, this._clock, {this.calorieEstimator});

  // ── Exercise catalog ───────────────────────────────────────────────────

  /// Alias-aware and attribute-aware search. The picker keeps the canonical
  /// [name] for display, but matching sees aliases, equipment, movement
  /// pattern, and the primary/secondary muscle rows.
  ///
  /// Normalizes common name variants so "push-up", "push up", "pushup", and
  /// simple plural forms all resolve to the same exercise.
  ///
  /// [category] carries the picker's facet chips, which match on the wider
  /// attribute set (mechanics, force, plane, muscle role) that plain search
  /// deliberately ignores.
  Stream<List<ExerciseCatalogData>> watchExercises({
    String? query,
    String? category,
    Set<int> recentIds = const {},
  }) {
    return watchExerciseCatalog().map(
      (snapshot) => snapshot.select(
        query: query,
        category: category,
        recentIds: recentIds,
      ),
    );
  }

  /// The whole catalog, alphabetical, with muscle rows and a prebuilt search
  /// index. Subscribe to this once per app rather than once per query.
  Stream<ExerciseCatalogSnapshot> watchExerciseCatalog() {
    final catalogQuery = _db.select(_db.exerciseCatalog)
      ..orderBy([(t) => OrderingTerm(expression: t.name)]);

    return catalogQuery.watch().asyncMap((catalog) async {
      final muscles = await _db.select(_db.exerciseMuscles).get();
      return ExerciseCatalogSnapshot.from(catalog, muscles);
    });
  }

  /// Splits the denormalized `aka` blob the importer writes as ", "-joined
  /// text back into individual aliases.
  static List<String> splitAka(String? aka) {
    if (aka == null || aka.trim().isEmpty) return const [];
    return [
      for (final part in aka.split(','))
        if (part.trim().isNotEmpty) part.trim(),
    ];
  }

  static String _normalizeExerciseSearchText(String? value) {
    final lower = (value ?? '')
        .toLowerCase()
        .replaceAll('š', 's')
        .replaceAll('č', 'c')
        .replaceAll('ć', 'c')
        .replaceAll('ž', 'z')
        .replaceAll('đ', 'd');
    final spaced = lower
        .replaceAll('&', ' and ')
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
        .trim();
    if (spaced.isEmpty) return '';
    return spaced
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .map(_singularSearchToken)
        .join(' ');
  }

  static String _singularSearchToken(String token) {
    if (token == 'abs') return token;
    if (token.length <= 2) return token;
    if (token.endsWith('ies')) {
      return '${token.substring(0, token.length - 3)}y';
    }
    if (token.endsWith('es') &&
        (token.endsWith('ches') ||
            token.endsWith('shes') ||
            token.endsWith('xes') ||
            token.endsWith('ses'))) {
      return token.substring(0, token.length - 2);
    }
    if (token.endsWith('s') && !token.endsWith('ss')) {
      return token.substring(0, token.length - 1);
    }
    return token;
  }

  static List<Set<String>> _searchTokenGroups(String? value) {
    final normalized = _normalizeExerciseSearchText(value);
    if (normalized.isEmpty) return const [];
    final words = normalized.split(' ').where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return const [];

    final groups = words.map(_searchAlternates).toList();
    final compact = normalized.replaceAll(' ', '');
    if (words.length == 1 && compact != words.single) {
      groups.single.add(compact);
    }
    return groups;
  }

  static Set<String> _searchAlternates(String token) {
    return {token, ...?_synonyms[token]};
  }

  static const _synonyms = <String, Set<String>>{
    'machine': {
      'machine',
      'selectorized',
      'plate loaded',
      'plateloaded',
      'iso lateral',
      'isolateral',
      'smith',
    },
    'maschine': {'machine'},
    'masina': {'machine'},
    'masine': {'machine'},
    'chest': {'chest', 'pec', 'pectoral'},
    'pec': {'chest', 'pec'},
    // Deliberately NOT expanded to bicep/biceps: combined with the muscle
    // fields in the search document that matched every exercise using the
    // biceps at all, which was 30% of the catalog.
    'curl': {'curl'},
    'curls': {'curl'},
    'pull': {'pull', 'row', 'pulldown'},
    'push': {'push', 'press'},
  };

  static String _searchDocument(
    ExerciseCatalogData exercise,
    List<ExerciseMuscleData> muscles,
  ) {
    // Only fields a user would plausibly type. Biomechanics (mechanics/force/
    // plane), loggingMetric and the muscle *role* strings are searchable via
    // the filter chips instead; including them here made "curl" match anything
    // with the biceps as a stabilizer, and "reps" match half the catalog.
    final parts = <String?>[
      exercise.name,
      exercise.aka,
      exercise.primaryMuscle,
      exercise.equipment,
      exercise.category,
      exercise.movementPattern,
      exercise.movementPatternRaw,
      exercise.modality,
      for (final muscle in muscles)
        if (muscle.role != 'stabilizer') muscle.muscle,
    ];
    final normalizedParts = parts
        .map(_normalizeExerciseSearchText)
        .where((part) => part.isNotEmpty)
        .toList();
    return [
      ...normalizedParts,
      for (final part in normalizedParts)
        if (part.contains(' ')) part.replaceAll(' ', ''),
    ].join(' ');
  }

  /// Granular muscle involvement for an exercise (drives the recovery engine
  /// and the exercise detail UI).
  Stream<List<ExerciseMuscleData>> watchExerciseMuscles(int exerciseId) {
    return (_db.select(
      _db.exerciseMuscles,
    )..where((t) => t.exerciseId.equals(exerciseId))).watch();
  }

  /// Creates a fully-attributed custom exercise. Legacy biomechanics columns
  /// (`mechanics`/`force`/`plane`/coarse `primaryMuscle`) are derived from the
  /// rich inputs so custom exercises behave like seeded ones everywhere.
  Future<ExerciseCatalogData> createCustomExercise({
    required String name,
    required List<String> primaryMuscles,
    List<String> secondaryMuscles = const [],
    List<String> stabilizers = const [],
    String category = 'strength',
    String? movementPattern,
    String modality = 'barbell',
    required String equipment,
    int cnsScore = 3,
    int recoveryImpact = 3,
    String loggingMetric = 'weight_reps',
    bool supportsWeightedBodyweight = false,
    List<String> attachments = const [],
    List<String> aliases = const [],
    int defaultRestSeconds = 120,
  }) async {
    final coarse = primaryMuscles.isEmpty
        ? 'Core'
        : ExerciseBiomechanics.coarseMuscle(primaryMuscles.first);
    return _db.transaction(() async {
      final id = await _db
          .into(_db.exerciseCatalog)
          .insert(
            ExerciseCatalogCompanion.insert(
              name: name,
              primaryMuscle: coarse,
              equipment: equipment,
              mechanics: ExerciseBiomechanics.mechanics(
                movementPattern,
                category,
              ),
              force: ExerciseBiomechanics.force(movementPattern, coarse),
              plane: ExerciseBiomechanics.plane(movementPattern),
              defaultRestSeconds: Value(defaultRestSeconds),
              isCustom: const Value(true),
              aka: Value(aliases.isEmpty ? null : aliases.join(', ')),
              category: Value(category),
              movementPattern: Value(movementPattern),
              modality: Value(modality),
              cnsScore: Value(cnsScore),
              recoveryImpact: Value(recoveryImpact),
              loggingMetric: Value(loggingMetric),
              supportsWeightedBodyweight: Value(supportsWeightedBodyweight),
              attachments: Value(
                attachments.isEmpty ? null : attachments.join(', '),
              ),
              // Hand-authored ⇒ treated as reviewed.
              isReviewed: const Value(true),
            ),
          );
      Future<void> writeMuscles(List<String> ms, String role) async {
        for (final m in ms) {
          await _db
              .into(_db.exerciseMuscles)
              .insert(
                ExerciseMusclesCompanion.insert(
                  exerciseId: id,
                  muscle: m,
                  role: role,
                ),
              );
        }
      }

      await writeMuscles(primaryMuscles, 'primary');
      await writeMuscles(secondaryMuscles, 'secondary');
      await writeMuscles(stabilizers, 'stabilizer');
      for (final a in aliases) {
        await _db
            .into(_db.exerciseAliases)
            .insert(ExerciseAliasesCompanion.insert(exerciseId: id, alias: a));
      }
      return (_db.select(
        _db.exerciseCatalog,
      )..where((t) => t.id.equals(id))).getSingle();
    });
  }

  // ── Sessions ───────────────────────────────────────────────────────────

  /// Returns the session id of the in-progress workout, if any.
  Stream<WorkoutSessionData?> watchActiveSession() {
    return (_db.select(_db.workoutSessions)
          ..where((t) => t.endedAt.isNull())
          ..orderBy([
            (t) =>
                OrderingTerm(expression: t.startedAt, mode: OrderingMode.desc),
          ])
          ..limit(1))
        .watchSingleOrNull();
  }

  /// Reopens a finished session so the active-workout screen can edit it.
  ///
  /// Returns false, changing nothing, while another workout is in progress:
  /// the active screen shows only the newest open session (see
  /// [watchActiveSession]), so the reopened one would sit hidden with no way
  /// to close it. Also false if [sessionId] is not a finished session.
  Future<bool> reopenForEdit(int sessionId) {
    return _db.transaction(() async {
      final otherOpen =
          await (_db.select(_db.workoutSessions)
                ..where(
                  (t) => t.endedAt.isNull() & t.id.equals(sessionId).not(),
                )
                ..limit(1))
              .getSingleOrNull();
      if (otherOpen != null) return false;
      final updated =
          await (_db.update(_db.workoutSessions)
                ..where((t) => t.id.equals(sessionId) & t.endedAt.isNotNull()))
              .write(const WorkoutSessionsCompanion(endedAt: Value(null)));
      return updated > 0;
    });
  }

  /// Closes a session reopened by [reopenForEdit], at [endedAt].
  ///
  /// Deliberately not [endSession]: the workout was already finished once, so
  /// its calories (estimated with heart rate at the time) and report stand.
  /// Only `ended_at` is restored.
  Future<void> closeReopenedSession(int sessionId, DateTime endedAt) async {
    await (_db.update(_db.workoutSessions)
          ..where((t) => t.id.equals(sessionId)))
        .write(WorkoutSessionsCompanion(endedAt: Value(endedAt)));
  }

  /// [sessionUuid] identifies this session across the phone<->watch wire
  /// protocol (Phase 1 of wear-sync remediation). Pass the watch's own UUID
  /// when adopting a session it already started, so future updates about it
  /// keep matching; omit it to mint a fresh one for a phone-started session.
  Future<int> startSession({
    String? notes,
    int? gymId,
    String? sessionUuid,
    String? icon,
  }) async {
    return _db
        .into(_db.workoutSessions)
        .insert(
          WorkoutSessionsCompanion.insert(
            startedAt: _clock.now(),
            notes: Value(notes),
            gymId: Value(gymId),
            sessionUuid: Value(sessionUuid ?? const Uuid().v4()),
            icon: Value(WorkoutIconGenerator.normalizeIcon(icon)),
          ),
        );
  }

  Future<void> setSessionGym(int sessionId, int? gymId) async {
    await (_db.update(_db.workoutSessions)
          ..where((t) => t.id.equals(sessionId)))
        .write(WorkoutSessionsCompanion(gymId: Value(gymId)));
  }

  Future<List<ExerciseCatalogData>> getExercisesForSession(
    int sessionId,
  ) async {
    final sessionExercises =
        await (_db.select(_db.workoutExercises)
              ..where((t) => t.sessionId.equals(sessionId))
              ..orderBy([(t) => OrderingTerm(expression: t.orderIndex)]))
            .get();
    if (sessionExercises.isEmpty) return const [];
    final exerciseIds = sessionExercises.map((e) => e.exerciseId).toSet();
    final exercises = await (_db.select(
      _db.exerciseCatalog,
    )..where((t) => t.id.isIn(exerciseIds))).get();
    final exerciseMap = {for (final e in exercises) e.id: e};
    return [
      for (final we in sessionExercises)
        if (exerciseMap.containsKey(we.exerciseId)) exerciseMap[we.exerciseId]!,
    ];
  }

  Future<void> _cleanupIncompleteSetsAndExercises(int sessionId) async {
    final sessionExercises = await (_db.select(
      _db.workoutExercises,
    )..where((t) => t.sessionId.equals(sessionId))).get();

    for (final we in sessionExercises) {
      // Delete sets that were not completed
      await (_db.delete(_db.setEntries)..where(
            (t) =>
                t.workoutExerciseId.equals(we.id) & t.isCompleted.equals(false),
          ))
          .go();

      // Check remaining completed sets
      final remainingSets =
          await (_db.select(_db.setEntries)
                ..where((t) => t.workoutExerciseId.equals(we.id))
                ..orderBy([(t) => OrderingTerm(expression: t.setIndex)]))
              .get();

      if (remainingSets.isEmpty) {
        // No completed sets for this exercise, delete the workout exercise
        await (_db.delete(
          _db.workoutExercises,
        )..where((t) => t.id.equals(we.id))).go();
      } else {
        // Re-index remaining sets so indexes are continuous
        for (var i = 0; i < remainingSets.length; i++) {
          if (remainingSets[i].setIndex != i) {
            await (_db.update(_db.setEntries)
                  ..where((t) => t.id.equals(remainingSets[i].id)))
                .write(SetEntriesCompanion(setIndex: Value(i)));
          }
        }
      }
    }

    // Re-index remaining workout exercises
    final remainingExercises =
        await (_db.select(_db.workoutExercises)
              ..where((t) => t.sessionId.equals(sessionId))
              ..orderBy([(t) => OrderingTerm(expression: t.orderIndex)]))
            .get();

    for (var i = 0; i < remainingExercises.length; i++) {
      if (remainingExercises[i].orderIndex != i) {
        await (_db.update(_db.workoutExercises)
              ..where((t) => t.id.equals(remainingExercises[i].id)))
            .write(WorkoutExercisesCompanion(orderIndex: Value(i)));
      }
    }
  }

  Future<void> endSession(
    int sessionId, {
    int? sessionRpe,
    DateTime? endedAt,
    int? caloriesBurned,
    String? photoPath,
  }) async {
    // Preserve intended/omitted work before cleanup erases unfinished rows.
    final existingSession = await (_db.select(
      _db.workoutSessions,
    )..where((s) => s.id.equals(sessionId))).getSingleOrNull();
    if (existingSession?.endedAt != null && endedAt == null) {
      try {
        await WorkoutReportRepository(_db, _clock).generate(sessionId);
      } catch (_) {}
      return;
    }
    try {
      await WorkoutReportJournal(_db, _clock).beforeFinish(sessionId);
    } catch (_) {
      // Optional reporting must not prevent the workout being saved.
    }
    await _cleanupIncompleteSetsAndExercises(sessionId);

    final session = await (_db.select(
      _db.workoutSessions,
    )..where((t) => t.id.equals(sessionId))).getSingleOrNull();
    final scheduledContext = await getScheduledSessionContext(sessionId);
    if (session != null) {
      final currentName = session.name?.trim() ?? '';
      final needsGeneratedName =
          currentName.isEmpty || currentName == 'Awesome Workout';
      final isPlaceholder = needsGeneratedName || currentName == 'Workout';
      final needsIcon =
          WorkoutIconGenerator.normalizeIcon(session.icon) == null;

      List<ExerciseCatalogData>? loadedExercises;
      Future<List<ExerciseCatalogData>> ensureExercises() async =>
          loadedExercises ??= await getExercisesForSession(sessionId);

      String? updatedName;
      if (scheduledContext?.isPreparedProgram == true) {
        if (isPlaceholder &&
            scheduledContext?.canonicalName != null &&
            scheduledContext!.canonicalName!.trim().isNotEmpty) {
          updatedName = scheduledContext.canonicalName!.trim();
        }
      } else if (needsGeneratedName) {
        updatedName = WorkoutNameGenerator.generate(await ensureExercises());
      }

      String? updatedIcon;
      if (needsIcon) {
        final effectiveName = updatedName ?? session.name;
        updatedIcon =
            WorkoutIconGenerator.normalizeIcon(scheduledContext?.icon) ??
            WorkoutIconGenerator.fromExercises(
              await ensureExercises(),
              fallbackName: effectiveName,
            );
      }

      if (updatedName != null || updatedIcon != null) {
        await (_db.update(
          _db.workoutSessions,
        )..where((t) => t.id.equals(sessionId))).write(
          WorkoutSessionsCompanion(
            name: updatedName != null
                ? Value(updatedName)
                : const Value.absent(),
            icon: updatedIcon != null
                ? Value(updatedIcon)
                : const Value.absent(),
          ),
        );
      }
    }

    final resolvedEnd = endedAt ?? _clock.now();
    final resolvedCalories =
        caloriesBurned ??
        (session == null
            ? 0
            : calorieEstimator != null
            ? await calorieEstimator!(session, resolvedEnd)
            : (await WorkoutEnergyService(
                _db,
                _clock,
              ).estimate(session: session, endedAt: resolvedEnd)).activeKcal);

    await (_db.update(
      _db.workoutSessions,
    )..where((t) => t.id.equals(sessionId))).write(
      WorkoutSessionsCompanion(
        endedAt: Value(resolvedEnd),
        // Only when given: ending again (a duration edit from history) must not
        // wipe the effort the user rated.
        sessionRpe: sessionRpe != null
            ? Value(normalizeEffort(sessionRpe))
            : const Value.absent(),
        caloriesBurned: Value(resolvedCalories),
        photoPath: photoPath != null ? Value(photoPath) : const Value.absent(),
      ),
    );

    // A session started from a scheduled workout only becomes 'done' here.
    // Starting one leaves the schedule 'in_progress'.
    await (_db.update(_db.scheduledWorkouts)
          ..where((t) => t.completedSessionId.equals(sessionId)))
        .write(const ScheduledWorkoutsCompanion(status: Value('done')));
    try {
      await WorkoutReportRepository(_db, _clock).generate(sessionId);
      await WorkoutBehaviorRepository(_db, _clock).capture(sessionId);
    } catch (_) {
      // Report retries when the finish screen or history opens.
    }
  }

  /// The session the importer wrote under [uuid].
  Future<WorkoutSessionData?> sessionByUuid(String uuid) => (_db.select(
    _db.workoutSessions,
  )..where((t) => t.sessionUuid.equals(uuid))).getSingleOrNull();

  Future<void> updateSessionPhoto(int sessionId, String? photoPath) async {
    final existing = await (_db.select(
      _db.workoutSessions,
    )..where((t) => t.id.equals(sessionId))).getSingleOrNull();
    await (_db.update(_db.workoutSessions)
          ..where((t) => t.id.equals(sessionId)))
        .write(WorkoutSessionsCompanion(photoPath: Value(photoPath)));
    if (existing?.photoPath != null && existing!.photoPath != photoPath) {
      await LocalPhotoStore.deleteStored(existing.photoPath);
    }
  }

  Future<void> updateSessionCalories(int sessionId, int? caloriesBurned) async {
    await (_db.update(_db.workoutSessions)
          ..where((t) => t.id.equals(sessionId)))
        .write(WorkoutSessionsCompanion(caloriesBurned: Value(caloriesBurned)));
  }

  Future<void> deleteSession(int sessionId) async {
    final existing = await (_db.select(
      _db.workoutSessions,
    )..where((t) => t.id.equals(sessionId))).getSingleOrNull();
    await _db.transaction(() async {
      await ExerciseHistoryRepository(_db, _clock).forgetSession(sessionId);
      final uuid = existing?.sessionUuid;
      if (uuid != null && uuid.isNotEmpty) {
        await WatchCommandInbox(_db).forgetWorkout(
          uuid,
          state: existing!.endedAt == null
              ? WatchDiscardQuestions.awaiting
              : '{}',
        );
      }
      final coaching = await (_db.select(
        _db.trainingCoachingProposals,
      )..where((p) => p.sourceSessionId.equals(sessionId))).get();
      if (coaching.isNotEmpty) {
        await (_db.delete(
          _db.trainingCoachingOverrides,
        )..where((o) => o.proposalId.isIn(coaching.map((p) => p.id)))).go();
        await (_db.delete(
          _db.trainingCoachingProposals,
        )..where((p) => p.sourceSessionId.equals(sessionId))).go();
      }
      await (_db.delete(
        _db.workoutBehaviorSnapshots,
      )..where((s) => s.sessionId.equals(sessionId))).go();
      await (_db.delete(
        _db.workoutReports,
      )..where((r) => r.sessionId.equals(sessionId))).go();
      await (_db.delete(
        _db.workoutReportEvents,
      )..where((r) => r.sessionId.equals(sessionId))).go();
      await (_db.delete(
        _db.workoutReportPlans,
      )..where((r) => r.sessionId.equals(sessionId))).go();
      final exerciseIds =
          (await (_db.select(
                _db.workoutExercises,
              )..where((t) => t.sessionId.equals(sessionId))).get())
              .map((e) => e.id)
              .toList();

      if (exerciseIds.isNotEmpty) {
        final setIds =
            (await (_db.select(
                  _db.setEntries,
                )..where((t) => t.workoutExerciseId.isIn(exerciseIds))).get())
                .map((s) => s.id)
                .toList();

        if (setIds.isNotEmpty) {
          await (_db.delete(
            _db.setAccessories,
          )..where((t) => t.setEntryId.isIn(setIds))).go();
          await (_db.delete(
            _db.setBands,
          )..where((t) => t.setEntryId.isIn(setIds))).go();
        }
        await (_db.delete(
          _db.setEntries,
        )..where((t) => t.workoutExerciseId.isIn(exerciseIds))).go();
        await (_db.delete(
          _db.workoutExercises,
        )..where((t) => t.sessionId.equals(sessionId))).go();
      }

      // Not something the FK would do on its own: a schedule pointing at this
      // session also loses the 'done' status it only gets from ending it.
      await (_db.update(
        _db.scheduledWorkouts,
      )..where((t) => t.completedSessionId.equals(sessionId))).write(
        const ScheduledWorkoutsCompanion(
          completedSessionId: Value(null),
          status: Value(ScheduleStatus.planned),
        ),
      );

      await (_db.delete(
        _db.workoutSessions,
      )..where((t) => t.id.equals(sessionId))).go();
    });
    if (existing?.photoPath != null) {
      await LocalPhotoStore.deleteStored(existing!.photoPath);
    }
  }

  Stream<List<WorkoutSessionData>> watchRecentSessions({int limit = 25}) {
    return (_db.select(_db.workoutSessions)
          ..where((t) => t.endedAt.isNotNull())
          ..orderBy([
            (t) =>
                OrderingTerm(expression: t.startedAt, mode: OrderingMode.desc),
          ])
          ..limit(limit))
        .watch();
  }

  /// Every finished workout, newest first: the history list, which groups
  /// them by month and so needs all of them, not just the latest 25.
  Stream<List<WorkoutSessionData>> watchHistorySessions() {
    return (_db.select(_db.workoutSessions)
          ..where((t) => t.endedAt.isNotNull() & t.deletedAt.isNull())
          ..orderBy([
            (t) =>
                OrderingTerm(expression: t.startedAt, mode: OrderingMode.desc),
          ]))
        .watch();
  }

  Stream<List<WorkoutSessionData>> watchCompletedSessions() {
    return (_db.select(_db.workoutSessions)
          ..where((t) => t.endedAt.isNotNull() & t.deletedAt.isNull())
          ..orderBy([
            (t) =>
                OrderingTerm(expression: t.startedAt, mode: OrderingMode.asc),
          ]))
        .watch();
  }

  Future<List<WorkoutSessionData>> getCompletedSessions() {
    return (_db.select(_db.workoutSessions)
          ..where((t) => t.endedAt.isNotNull() & t.deletedAt.isNull())
          ..orderBy([
            (t) =>
                OrderingTerm(expression: t.startedAt, mode: OrderingMode.asc),
          ]))
        .get();
  }

  Stream<WorkoutSessionData> watchSession(int sessionId) {
    return (_db.select(
      _db.workoutSessions,
    )..where((t) => t.id.equals(sessionId))).watchSingle();
  }

  /// How hard the workout felt, 1–10; null takes the rating back.
  Future<void> setSessionEffort(int sessionId, int? effort) async {
    await (_db.update(
      _db.workoutSessions,
    )..where((t) => t.id.equals(sessionId))).write(
      WorkoutSessionsCompanion(sessionRpe: Value(normalizeEffort(effort))),
    );
  }

  Future<void> updateSessionName(int sessionId, String name) async {
    await (_db.update(_db.workoutSessions)
          ..where((t) => t.id.equals(sessionId)))
        .write(WorkoutSessionsCompanion(name: Value(name)));
  }

  Future<void> updateSessionIcon(int sessionId, String? icon) async {
    await (_db.update(
      _db.workoutSessions,
    )..where((t) => t.id.equals(sessionId))).write(
      WorkoutSessionsCompanion(
        icon: Value(WorkoutIconGenerator.normalizeIcon(icon)),
      ),
    );
  }

  /// Resolves owning scheduled-program metadata for [sessionId], if started
  /// from a scheduled program day or one-off scheduled workout.
  Future<ScheduledProgramSessionInfo?> getScheduledSessionContext(
    int sessionId,
  ) async {
    final schedule =
        await (_db.select(_db.scheduledWorkouts)
              ..where(
                (t) =>
                    t.completedSessionId.equals(sessionId) &
                    t.deletedAt.isNull(),
              )
              ..limit(1))
            .getSingleOrNull();
    if (schedule == null) return null;

    final day = schedule.programDayId == null
        ? null
        : await (_db.select(_db.programDays)
                ..where((t) => t.id.equals(schedule.programDayId!)))
              .getSingleOrNull();
    final templateId = schedule.templateIdOverride ?? day?.templateId;
    final template = templateId == null
        ? null
        : await (_db.select(
            _db.workoutTemplates,
          )..where((t) => t.id.equals(templateId))).getSingleOrNull();

    String? oneOffName;
    String? oneOffIcon;
    if (schedule.oneOffPlanJson != null &&
        schedule.templateIdOverride == null) {
      try {
        final decoded = jsonDecode(schedule.oneOffPlanJson!);
        if (decoded is Map) {
          oneOffName = (decoded['name'] as String?)?.trim();
          oneOffIcon = WorkoutIconGenerator.normalizeIcon(
            decoded['icon'] as String?,
          );
        }
      } catch (_) {}
    }

    final canonicalName = (oneOffName != null && oneOffName.isNotEmpty)
        ? oneOffName
        : (day?.name.trim().isNotEmpty ?? false)
        ? day!.name.trim()
        : (day?.slotLabel?.trim().isNotEmpty ?? false)
        ? day!.slotLabel!.trim()
        : (template?.name.trim().isNotEmpty ?? false)
        ? template!.name.trim()
        : null;

    final storedIcon = schedule.templateIdOverride != null
        ? (WorkoutIconGenerator.normalizeIcon(template?.icon) ??
              WorkoutIconGenerator.normalizeIcon(day?.icon))
        : (oneOffIcon ??
              WorkoutIconGenerator.normalizeIcon(day?.icon) ??
              WorkoutIconGenerator.normalizeIcon(template?.icon));

    final resolvedIcon =
        storedIcon ??
        WorkoutIconGenerator.resolveProgramDayIcon(dayName: canonicalName);

    return ScheduledProgramSessionInfo(
      canonicalName: canonicalName,
      icon: resolvedIcon,
      programId: schedule.programId,
      programDayId: schedule.programDayId,
      templateId: templateId,
    );
  }

  // ── Session exercises + sets ───────────────────────────────────────────

  Stream<List<WorkoutExerciseData>> watchSessionExercises(int sessionId) {
    return (_db.select(_db.workoutExercises)
          ..where((t) => t.sessionId.equals(sessionId))
          ..orderBy([(t) => OrderingTerm(expression: t.orderIndex)]))
        .watch();
  }

  Stream<List<SetEntryData>> watchSetsForWorkoutExercise(
    int workoutExerciseId,
  ) {
    return (_db.select(_db.setEntries)
          ..where((t) => t.workoutExerciseId.equals(workoutExerciseId))
          ..orderBy([(t) => OrderingTerm(expression: t.setIndex)]))
        .watch();
  }

  Future<ActiveWorkoutNotificationTarget?> activeNotificationTargetForSession(
    int sessionId, {
    int? focusedWorkoutExerciseId,
  }) async {
    // Reads run inside a transaction so a concurrent write landing between the
    // exercises/catalog/sets queries below can't be observed as a transient
    // "exercise with no sets yet" state, which previously fell back to a
    // generic "Workout in progress" notification title mid-workout.
    return _db.transaction(() async {
      final exercises =
          await (_db.select(_db.workoutExercises)
                ..where((t) => t.sessionId.equals(sessionId))
                ..orderBy([(t) => OrderingTerm(expression: t.orderIndex)]))
              .get();
      if (exercises.isEmpty) return null;

      final catalog = await _db.select(_db.exerciseCatalog).get();
      final setsByWorkoutExerciseId = <int, List<SetEntryData>>{};
      for (final exercise in exercises) {
        setsByWorkoutExerciseId[exercise.id] =
            await (_db.select(_db.setEntries)
                  ..where((t) => t.workoutExerciseId.equals(exercise.id))
                  ..orderBy([(t) => OrderingTerm(expression: t.setIndex)]))
                .get();
      }

      return selectActiveWorkoutNotificationTarget(
        exercises: exercises,
        setsByWorkoutExerciseId: setsByWorkoutExerciseId,
        catalog: catalog,
        focusedWorkoutExerciseId: focusedWorkoutExerciseId,
      );
    });
  }

  Stream<ActiveWorkoutNotificationTarget?>
  watchActiveNotificationTargetForSession(
    int sessionId, {
    int? focusedWorkoutExerciseId,
  }) {
    return _db
        .customSelect(
          'SELECT 1',
          readsFrom: {
            _db.workoutExercises,
            _db.setEntries,
            _db.exerciseCatalog,
          },
        )
        .watch()
        .asyncMap(
          (_) => activeNotificationTargetForSession(
            sessionId,
            focusedWorkoutExerciseId: focusedWorkoutExerciseId,
          ),
        );
  }

  Future<int> addExerciseToSession({
    required int sessionId,
    required int exerciseId,
    String? equipmentVariant,
    String? machineConfigJson,
    int? targetSets,
    int? targetReps,
    int? targetRepsMax,
    double? targetWeightKg,
    int? targetDurationSeconds,
    String? plannedIntent,
  }) async {
    final existing = await (_db.select(
      _db.workoutExercises,
    )..where((t) => t.sessionId.equals(sessionId))).get();
    final nextIndex = existing.length;

    // `exerciseId` is caller-supplied and can name a merged-away or removed
    // catalogue row (exercise_merge remaps ids). `getSingle()` throws
    // `StateError` on zero rows, and one reachable caller is the widget
    // MethodChannel handler's unawaited post-frame callback — where the throw
    // has no handler at all.
    final exercise = await (_db.select(
      _db.exerciseCatalog,
    )..where((t) => t.id.equals(exerciseId))).getSingleOrNull();
    if (exercise == null) {
      throw NotFoundFailure('No exercise in the catalogue with id $exerciseId');
    }

    await WorkoutReportJournal(_db, _clock).capture(sessionId);
    final workoutExerciseId = await _db
        .into(_db.workoutExercises)
        .insert(
          WorkoutExercisesCompanion.insert(
            sessionId: sessionId,
            exerciseId: exerciseId,
            orderIndex: nextIndex,
            targetRestSeconds: Value(exercise.defaultRestSeconds),
            equipmentVariant: Value(equipmentVariant),
            machineConfigJson: Value(machineConfigJson),
          ),
        );

    double? bodyweight;
    if (exercise.supportsWeightedBodyweight || equipmentVariant == 'weighted') {
      final bwRow =
          await (_db.select(_db.bodyMeasurements)
                ..where(
                  (t) => t.metric.equals('bodyweight') & t.deletedAt.isNull(),
                )
                ..orderBy([
                  (t) => OrderingTerm(
                    expression: t.dateIso,
                    mode: OrderingMode.desc,
                  ),
                  (t) =>
                      OrderingTerm(expression: t.id, mode: OrderingMode.desc),
                ])
                ..limit(1))
              .getSingleOrNull();
      bodyweight = bwRow?.value;
    }

    final progression = await (_db.select(
      _db.exerciseProgressions,
    )..where((t) => t.exerciseId.equals(exerciseId))).getSingleOrNull();

    final int setsToCreate =
        targetSets ??
        ((progression?.autoAddSets ?? false)
            ? (progression?.autoAddSetsCount ?? 3)
            : 1);

    final isAmrap =
        plannedIntent == 'amrap' ||
        (plannedIntent == null &&
            targetReps == null &&
            isBodyweightAmrapVariant(
              exercise: exercise,
              equipmentVariant: equipmentVariant,
            ));
    final effectiveIntent = isAmrap ? 'amrap' : plannedIntent;
    final hasCalisthenicsPlan =
        targetSets != null &&
        equipmentVariant != null &&
        const ['band', 'bodyweight', 'weighted'].contains(equipmentVariant);

    for (int i = 0; i < (setsToCreate > 0 ? setsToCreate : 1); i++) {
      await _db
          .into(_db.setEntries)
          .insert(
            SetEntriesCompanion.insert(
              workoutExerciseId: workoutExerciseId,
              setIndex: i,
              weightKg: 0,
              reps: 0,
              bodyweightKg: Value(bodyweight),
              plannedRepsMin: Value(targetReps),
              plannedRepsMax: Value(targetRepsMax ?? targetReps),
              plannedWeightKg: Value(targetWeightKg),
              plannedIntent: Value(effectiveIntent),
              durationSeconds: Value(targetDurationSeconds),
              setTypeMetaJson: Value(
                hasCalisthenicsPlan
                    ? CalisthenicsSetPlan(
                        equipmentVariant,
                        targetDurationSeconds,
                      ).encode()
                    : null,
              ),
            ),
          );
    }

    await WorkoutReportJournal(
      _db,
      _clock,
    ).forExercise(workoutExerciseId, 'add_exercise');
    return workoutExerciseId;
  }

  /// Variant chosen at log time; null falls back to the catalog modality.
  ///
  /// When [resetUncompletedTargets] is true (the default for phone UI changes),
  /// uncompleted sets lose stale planned loads/reps from the old variant so
  /// switching between Weighted (double progression) and Bodyweight (AMRAP)
  /// never carries weighted reps over to bodyweight sets or vice versa.
  Future<void> setEquipmentVariant({
    required int workoutExerciseId,
    String? equipmentVariant,
    bool resetUncompletedTargets = true,
  }) async {
    await _db.transaction(() async {
      final we = await (_db.select(
        _db.workoutExercises,
      )..where((t) => t.id.equals(workoutExerciseId))).getSingleOrNull();
      await (_db.update(
        _db.workoutExercises,
      )..where((t) => t.id.equals(workoutExerciseId))).write(
        WorkoutExercisesCompanion(equipmentVariant: Value(equipmentVariant)),
      );
      if (!resetUncompletedTargets || we == null) return;
      final exercise = await (_db.select(
        _db.exerciseCatalog,
      )..where((t) => t.id.equals(we.exerciseId))).getSingleOrNull();
      if (exercise == null) return;

      final toAmrap = isBodyweightAmrapVariant(
        exercise: exercise,
        equipmentVariant: equipmentVariant,
      );
      final effectiveVariant = equipmentVariant ?? exercise.modality;
      double? bodyweight;
      if (exercise.supportsWeightedBodyweight ||
          effectiveVariant == 'weighted') {
        final bwRow =
            await (_db.select(_db.bodyMeasurements)
                  ..where(
                    (t) => t.metric.equals('bodyweight') & t.deletedAt.isNull(),
                  )
                  ..orderBy([
                    (t) => OrderingTerm(
                      expression: t.dateIso,
                      mode: OrderingMode.desc,
                    ),
                    (t) =>
                        OrderingTerm(expression: t.id, mode: OrderingMode.desc),
                  ])
                  ..limit(1))
                .getSingleOrNull();
        bodyweight = bwRow?.value;
      }

      final openSets =
          await (_db.select(_db.setEntries)..where(
                (t) =>
                    t.workoutExerciseId.equals(workoutExerciseId) &
                    t.isCompleted.equals(false),
              ))
              .get();
      for (final set in openSets) {
        String? updatedMeta = set.setTypeMetaJson;
        if (updatedMeta != null) {
          try {
            final decoded = jsonDecode(updatedMeta);
            if (decoded is Map) {
              final map = Map<String, dynamic>.from(decoded);
              map.remove('weightExplicitlyEntered');
              if (map['calisthenicsPlan'] is Map &&
                  const [
                    'band',
                    'bodyweight',
                    'weighted',
                  ].contains(effectiveVariant)) {
                final plan = Map<String, dynamic>.from(
                  map['calisthenicsPlan'] as Map,
                );
                plan['variant'] = effectiveVariant;
                map['calisthenicsPlan'] = plan;
              }
              updatedMeta = map.isEmpty ? null : jsonEncode(map);
            }
          } catch (_) {}
        }

        final isStandardWork = !set.isWarmup && set.setType == 'standard';
        final nextIntent = toAmrap && isStandardWork
            ? 'amrap'
            : (set.plannedIntent == 'amrap' ? null : set.plannedIntent);
        await (_db.update(
          _db.setEntries,
        )..where((t) => t.id.equals(set.id))).write(
          SetEntriesCompanion(
            weightKg: const Value(0),
            reps: const Value(0),
            bodyweightKg: set.bodyweightKg == null && bodyweight != null
                ? Value(bodyweight)
                : const Value.absent(),
            plannedWeightKg: const Value(null),
            plannedPercentOf1Rm: const Value(null),
            plannedRepsMin: const Value(null),
            plannedRepsMax: const Value(null),
            plannedRpeX10: toAmrap && isStandardWork
                ? const Value(null)
                : const Value.absent(),
            plannedIntent: Value(nextIntent),
            setTypeMetaJson: Value(updatedMeta),
          ),
        );
      }
    });
  }

  /// Stores the per-log machine settings and upserts the recallable saved
  /// config for this exercise×gym (V2 §11).
  Future<void> setMachineConfig({
    required int workoutExerciseId,
    required String settingsJson,
    int? gymId,
  }) async {
    // Concurrent removal of the exercise (watch sync, buddy apply) makes
    // `getSingle()` throw rather than return nothing.
    final we = await (_db.select(
      _db.workoutExercises,
    )..where((t) => t.id.equals(workoutExerciseId))).getSingleOrNull();
    if (we == null) {
      throw NotFoundFailure('No workout exercise with id $workoutExerciseId');
    }
    await _db.transaction(() async {
      await (_db.update(
        _db.workoutExercises,
      )..where((t) => t.id.equals(workoutExerciseId))).write(
        WorkoutExercisesCompanion(machineConfigJson: Value(settingsJson)),
      );
      final saved =
          await (_db.select(_db.machineSettings)..where(
                (t) =>
                    t.exerciseId.equals(we.exerciseId) &
                    (gymId == null ? t.gymId.isNull() : t.gymId.equals(gymId)),
              ))
              .getSingleOrNull();
      if (saved == null) {
        await _db
            .into(_db.machineSettings)
            .insert(
              MachineSettingsCompanion.insert(
                exerciseId: we.exerciseId,
                gymId: Value(gymId),
                settingsJson: settingsJson,
                updatedAt: Value(_clock.now()),
              ),
            );
      } else {
        await (_db.update(
          _db.machineSettings,
        )..where((t) => t.id.equals(saved.id))).write(
          MachineSettingsCompanion(
            settingsJson: Value(settingsJson),
            updatedAt: Value(_clock.now()),
          ),
        );
      }
    });
  }

  /// Last saved machine config for this exercise at this gym (falling back to
  /// the gym-agnostic config) — pre-fills the machine settings sheet.
  Future<MachineSettingData?> recallMachineConfig({
    required int exerciseId,
    int? gymId,
  }) async {
    if (gymId != null) {
      final atGym =
          await (_db.select(_db.machineSettings)..where(
                (t) => t.exerciseId.equals(exerciseId) & t.gymId.equals(gymId),
              ))
              .getSingleOrNull();
      if (atGym != null) return atGym;
    }
    return (_db.select(_db.machineSettings)
          ..where((t) => t.exerciseId.equals(exerciseId) & t.gymId.isNull()))
        .getSingleOrNull();
  }

  Future<void> removeWorkoutExercise(int workoutExerciseId) async {
    await _db.transaction(() async {
      await WorkoutReportJournal(
        _db,
        _clock,
      ).forExercise(workoutExerciseId, 'remove_exercise');
      final setIds =
          (await (_db.select(_db.setEntries)..where(
                    (t) => t.workoutExerciseId.equals(workoutExerciseId),
                  ))
                  .get())
              .map((s) => s.id)
              .toList();

      if (setIds.isNotEmpty) {
        await (_db.delete(
          _db.setAccessories,
        )..where((t) => t.setEntryId.isIn(setIds))).go();
        await (_db.delete(
          _db.setBands,
        )..where((t) => t.setEntryId.isIn(setIds))).go();
      }
      await (_db.delete(
        _db.setEntries,
      )..where((t) => t.workoutExerciseId.equals(workoutExerciseId))).go();
      await (_db.delete(
        _db.workoutExercises,
      )..where((t) => t.id.equals(workoutExerciseId))).go();
    });
  }

  Future<void> reorderWorkoutExercises({
    required int sessionId,
    required int oldIndex,
    required int newIndex,
  }) async {
    final rows =
        await (_db.select(_db.workoutExercises)
              ..where((t) => t.sessionId.equals(sessionId))
              ..orderBy([(t) => OrderingTerm(expression: t.orderIndex)]))
            .get();
    if (oldIndex < 0 || oldIndex >= rows.length) return;
    var targetIndex = newIndex;
    if (targetIndex > oldIndex) targetIndex -= 1;
    targetIndex = targetIndex.clamp(0, rows.length - 1);
    if (targetIndex == oldIndex) return;

    final reordered = List<WorkoutExerciseData>.from(rows);
    final moved = reordered.removeAt(oldIndex);
    reordered.insert(targetIndex, moved);

    await _db.transaction(() async {
      for (var i = 0; i < reordered.length; i++) {
        await (_db.update(_db.workoutExercises)
              ..where((t) => t.id.equals(reordered[i].id)))
            .write(WorkoutExercisesCompanion(orderIndex: Value(i)));
      }
    });
  }

  /// Persists a full reorder in one shot, given the exercises' new order.
  ///
  /// Used by the reorder-mode drag, which moves superset groups as a single
  /// unit — the caller flattens the moved group back into member order
  /// before calling this, so `orderedWorkoutExerciseIds` already reflects
  /// the desired final `orderIndex` for every row.
  Future<void> reorderWorkoutExerciseGroups({
    required int sessionId,
    required List<int> orderedWorkoutExerciseIds,
  }) async {
    await _db.transaction(() async {
      for (var i = 0; i < orderedWorkoutExerciseIds.length; i++) {
        await (_db.update(_db.workoutExercises)..where(
              (t) =>
                  t.id.equals(orderedWorkoutExerciseIds[i]) &
                  t.sessionId.equals(sessionId),
            ))
            .write(WorkoutExercisesCompanion(orderIndex: Value(i)));
      }
    });
  }

  Future<void> linkWorkoutExercises({
    required int sessionId,
    required int sourceWorkoutExerciseId,
    required int targetWorkoutExerciseId,
  }) async {
    final rows =
        await (_db.select(_db.workoutExercises)
              ..where((t) => t.sessionId.equals(sessionId))
              ..orderBy([(t) => OrderingTerm(expression: t.orderIndex)]))
            .get();
    final source = rows
        .where((r) => r.id == sourceWorkoutExerciseId)
        .firstOrNull;
    final target = rows
        .where((r) => r.id == targetWorkoutExerciseId)
        .firstOrNull;
    if (source == null || target == null || source.id == target.id) return;

    // Linking two supersets makes one of them: every partner comes along.
    final joined = {?source.supersetGroup, ?target.supersetGroup};
    final members = rows
        .where(
          (r) =>
              r.id == source.id ||
              r.id == target.id ||
              joined.contains(r.supersetGroup),
        )
        .toList();
    if (members.length > maxSupersetMembers) return;
    final maxGroup = rows
        .map((r) => r.supersetGroup ?? 0)
        .fold<int>(0, (a, b) => a > b ? a : b);
    final group = source.supersetGroup ?? target.supersetGroup ?? maxGroup + 1;

    // Partners stand together, so every screen and the watch list them alike.
    final memberIds = {for (final m in members) m.id};
    final first = rows.indexWhere((r) => memberIds.contains(r.id));
    final order = [
      ...rows.take(first),
      ...members,
      ...rows.skip(first).where((r) => !memberIds.contains(r.id)),
    ];

    await _db.transaction(() async {
      await (_db.update(_db.workoutExercises)
            ..where((t) => t.id.isIn(memberIds)))
          .write(WorkoutExercisesCompanion(supersetGroup: Value(group)));
      for (final (i, row) in order.indexed) {
        if (row.orderIndex == i) continue;
        await (_db.update(_db.workoutExercises)
              ..where((t) => t.id.equals(row.id)))
            .write(WorkoutExercisesCompanion(orderIndex: Value(i)));
      }
    });
  }

  /// Takes an exercise out of its superset. A partner left alone is no
  /// superset either.
  Future<void> unlinkWorkoutExercise(int workoutExerciseId) =>
      _db.transaction(() async {
        final row = await (_db.select(
          _db.workoutExercises,
        )..where((t) => t.id.equals(workoutExerciseId))).getSingleOrNull();
        final group = row?.supersetGroup;
        if (row == null || group == null) return;
        final partners =
            await (_db.select(_db.workoutExercises)..where(
                  (t) =>
                      t.sessionId.equals(row.sessionId) &
                      t.supersetGroup.equals(group) &
                      t.id.equals(row.id).not(),
                ))
                .get();
        await (_db.update(_db.workoutExercises)..where(
              (t) => t.id.isIn([
                row.id,
                if (partners.length == 1) partners.single.id,
              ]),
            ))
            .write(const WorkoutExercisesCompanion(supersetGroup: Value(null)));
      });

  /// The rest after each set of this exercise; 0 is no rest.
  Future<void> setRestSeconds(int workoutExerciseId, int seconds) =>
      (_db.update(_db.workoutExercises)
            ..where((t) => t.id.equals(workoutExerciseId)))
          .write(WorkoutExercisesCompanion(targetRestSeconds: Value(seconds)));

  Future<void> substituteExercise({
    required int workoutExerciseId,
    required int newExerciseId,
    bool permanently = false,
    String? reason,
    bool preserveCompletedSets = true,
  }) async {
    final we = await (_db.select(
      _db.workoutExercises,
    )..where((t) => t.id.equals(workoutExerciseId))).getSingle();
    final oldExerciseId = we.exerciseId;

    await _db.transaction(() async {
      final replacement = await (_db.select(
        _db.exerciseCatalog,
      )..where((c) => c.id.equals(newExerciseId))).getSingle();
      await WorkoutReportJournal(_db, _clock).forExercise(
        workoutExerciseId,
        'substitute',
        details: {'newExerciseId': newExerciseId, 'newName': replacement.name},
        reason: reason,
      );
      var targetId = workoutExerciseId;
      final completed =
          await (_db.select(_db.setEntries)..where(
                (s) =>
                    s.workoutExerciseId.equals(workoutExerciseId) &
                    s.isCompleted.equals(true),
              ))
              .get();
      if (completed.isNotEmpty && preserveCompletedSets) {
        // Completed sets must retain their original movement identity.
        await _db.customUpdate(
          'UPDATE workout_exercises SET order_index = order_index + 1 '
          'WHERE session_id = ? AND order_index > ?',
          variables: [Variable(we.sessionId), Variable(we.orderIndex)],
          updates: {_db.workoutExercises},
        );
        targetId = await _db
            .into(_db.workoutExercises)
            .insert(
              we
                  .toCompanion(false)
                  .copyWith(
                    id: const Value.absent(),
                    exerciseId: Value(newExerciseId),
                    orderIndex: Value(we.orderIndex + 1),
                    equipmentVariant: const Value(null),
                    machineConfigJson: const Value(null),
                    syncUuid: Value(const Uuid().v4()),
                    syncedAt: const Value(null),
                  ),
            );
        await (_db.update(_db.setEntries)..where(
              (s) =>
                  s.workoutExerciseId.equals(workoutExerciseId) &
                  s.isCompleted.equals(false),
            ))
            .write(SetEntriesCompanion(workoutExerciseId: Value(targetId)));
      }
      await (_db.update(
        _db.workoutExercises,
      )..where((t) => t.id.equals(targetId))).write(
        WorkoutExercisesCompanion(
          exerciseId: Value(newExerciseId),
          // The old lift's equipment variant says nothing about the new
          // one; null falls back to the new exercise's own modality.
          equipmentVariant: const Value(null),
          machineConfigJson: const Value(null),
        ),
      );

      // Everything still to be done was loaded or typed for the OLD lift: the
      // absolute load (plan and entered) and the entered RPE. Clearing it lets
      // the card derive the target from the new exercise's own history, so
      // progressive overload starts from what the user last did on it. The
      // prescribed rep range / RPE belong to the slot and stay. Completed sets
      // are history and are never touched.
      await (_db.update(_db.setEntries)..where(
            (t) =>
                t.workoutExerciseId.equals(targetId) &
                t.isCompleted.equals(false),
          ))
          .write(
            const SetEntriesCompanion(
              weightKg: Value(0),
              reps: Value(0),
              rpeX10: Value(null),
              plannedWeightKg: Value(null),
              plannedPercentOf1Rm: Value(null),
            ),
          );
    });

    // Only a template-driven day is edited here. A program day's blueprint is
    // rotation-aware (a stale `program_day_exercises` write is shadowed by its
    // `rotation_assignments`), so the caller makes that swap permanent through
    // `ProgramsRepository.replaceProgramExerciseSlot` with an explicit scope.
    if (permanently) {
      final schedule =
          await (_db.select(_db.scheduledWorkouts)
                ..where((t) => t.completedSessionId.equals(we.sessionId)))
              .getSingleOrNull();
      if (schedule == null) return;
      final day =
          await (_db.select(_db.programDays)
                ..where((t) => t.id.equals(schedule.programDayId ?? -1)))
              .getSingleOrNull();
      final effectiveTemplateId =
          schedule.templateIdOverride ?? day?.templateId;
      if (effectiveTemplateId == null) return;
      await (_db.update(_db.templateExercises)..where(
            (t) =>
                t.templateId.equals(effectiveTemplateId) &
                t.exerciseId.equals(oldExerciseId),
          ))
          .write(TemplateExercisesCompanion(exerciseId: Value(newExerciseId)));
    }
  }

  // ── Sets ───────────────────────────────────────────────────────────────

  Future<int> addSet({
    required int workoutExerciseId,
    required double weightKg,
    required int reps,
    int? rpeX10,
    bool isWarmup = false,
    bool isCompleted = false,
    String setType = 'standard',
    String? setTypeMetaJson,
    double? bodyweightKg,
    double? chainsKg,
    DateTime? completedAt,
    // Non-rep logging metrics (EXR-05). Null means "this movement is not
    // measured that way" — see the column comments on SetEntries.
    int? durationSeconds,
    double? distanceM,
    int? calories,
    String? plannedIntent,
  }) async {
    final existing = await (_db.select(
      _db.setEntries,
    )..where((t) => t.workoutExerciseId.equals(workoutExerciseId))).get();
    if (!isWarmup) {
      await WorkoutReportJournal(
        _db,
        _clock,
      ).forExercise(workoutExerciseId, 'add_set');
    }
    final nextIndex = existing.length;
    return _db
        .into(_db.setEntries)
        .insert(
          SetEntriesCompanion.insert(
            workoutExerciseId: workoutExerciseId,
            setIndex: nextIndex,
            weightKg: weightKg,
            reps: reps,
            rpeX10: Value(rpeX10),
            isWarmup: Value(isWarmup),
            isCompleted: Value(isCompleted),
            completedAt: isCompleted
                ? Value(completedAt ?? _clock.now())
                : const Value.absent(),
            setType: Value(setType),
            setTypeMetaJson: Value(setTypeMetaJson),
            bodyweightKg: Value(bodyweightKg),
            chainsKg: Value(chainsKg),
            durationSeconds: Value(durationSeconds),
            distanceM: Value(distanceM),
            calories: Value(calories),
            plannedIntent: Value(plannedIntent),
          ),
        );
  }

  /// Restore the frozen assisted prescription before any work has been logged.
  Future<bool> undoAutomaticProgression(
    int workoutExerciseId,
  ) => _db.transaction(() async {
    final sets = await watchSetsForWorkoutExercise(workoutExerciseId).first;
    if (sets.any((s) => s.isCompleted)) return false;
    Map<String, dynamic>? original;
    for (final set in sets) {
      final meta = jsonDecode(set.setTypeMetaJson ?? '{}');
      if (meta is! Map || meta['promotionOriginal'] is! Map) continue;
      final old = Map<String, dynamic>.from(meta['promotionOriginal'] as Map);
      original ??= old;
      await (_db.update(
        _db.setEntries,
      )..where((t) => t.id.equals(set.id))).write(
        SetEntriesCompanion(
          plannedRepsMin: Value(old['repsMin'] as int?),
          plannedRepsMax: Value(old['repsMax'] as int?),
          plannedWeightKg: Value((old['weightKg'] as num?)?.toDouble()),
          plannedRpeX10: Value(old['rpeX10'] as int?),
          plannedRir: Value(old['rir'] as int?),
          plannedPercentOf1Rm: Value((old['percentOf1Rm'] as num?)?.toDouble()),
          plannedIntent: Value(old['intent'] as String?),
          setTypeMetaJson: Value(old['meta'] as String?),
          weightKg: const Value(0),
          reps: const Value(0),
        ),
      );
    }
    if (original == null) return false;
    await (_db.update(
      _db.workoutExercises,
    )..where((t) => t.id.equals(workoutExerciseId))).write(
      WorkoutExercisesCompanion(
        exerciseId: Value(original['exerciseId'] as int),
        equipmentVariant: Value(original['variant'] as String?),
        plannedPrescriptionWhy: Value(original['why'] as String?),
      ),
    );
    return true;
  });

  Future<void> updateSet({
    required int setId,
    double? weightKg,
    int? reps,
    int? rpeX10,
    bool clearRpe = false,
    bool markWeightEntered = true,
    bool? isWarmup,
    bool? isCompleted,
    String? setType,
    String? setTypeMetaJson,
    bool clearSetTypeMetaJson = false,
    double? bodyweightKg,
    bool clearBodyweightKg = false,
    double? chainsKg,
    bool clearChainsKg = false,
    DateTime? completedAt,
    // Non-rep logging metrics (EXR-05). Same absent/null/clear idiom as
    // bodyweightKg and chainsKg above: passing null leaves the stored value
    // alone, the clear flag writes SQL NULL. 0013 made these nullable so
    // "not measured this way" stays distinguishable from "measured, and zero".
    int? durationSeconds,
    bool clearDurationSeconds = false,
    double? distanceM,
    bool clearDistanceM = false,
    int? calories,
    bool clearCalories = false,
  }) async {
    if (weightKg == 0 && markWeightEntered && !clearSetTypeMetaJson) {
      final existing = await (_db.select(
        _db.setEntries,
      )..where((t) => t.id.equals(setId))).getSingleOrNull();
      Map<String, dynamic> meta;
      try {
        meta = Map<String, dynamic>.from(
          jsonDecode(setTypeMetaJson ?? existing?.setTypeMetaJson ?? '{}')
              as Map,
        );
      } catch (_) {
        meta = {};
      }
      meta['weightExplicitlyEntered'] = true;
      setTypeMetaJson = jsonEncode(meta);
    }
    if (isCompleted == true) {
      final set = await (_db.select(
        _db.setEntries,
      )..where((s) => s.id.equals(setId))).getSingleOrNull();
      if (set != null) {
        final e = await (_db.select(
          _db.workoutExercises,
        )..where((e) => e.id.equals(set.workoutExerciseId))).getSingleOrNull();
        if (e != null) {
          await WorkoutReportJournal(_db, _clock).capture(e.sessionId);
        }
      }
    }
    await (_db.update(_db.setEntries)..where((t) => t.id.equals(setId))).write(
      SetEntriesCompanion(
        weightKg: weightKg == null ? const Value.absent() : Value(weightKg),
        reps: reps == null ? const Value.absent() : Value(reps),
        rpeX10: clearRpe
            ? const Value(null)
            : rpeX10 == null
            ? const Value.absent()
            : Value(rpeX10),
        isWarmup: isWarmup == null ? const Value.absent() : Value(isWarmup),
        isCompleted: isCompleted == null
            ? const Value.absent()
            : Value(isCompleted),
        completedAt: isCompleted == true
            ? Value(completedAt ?? _clock.now())
            : const Value.absent(),
        setType: setType == null ? const Value.absent() : Value(setType),
        setTypeMetaJson: clearSetTypeMetaJson
            ? const Value(null)
            : setTypeMetaJson == null
            ? const Value.absent()
            : Value(setTypeMetaJson),
        bodyweightKg: clearBodyweightKg
            ? const Value(null)
            : bodyweightKg == null
            ? const Value.absent()
            : Value(bodyweightKg),
        chainsKg: clearChainsKg
            ? const Value(null)
            : chainsKg == null
            ? const Value.absent()
            : Value(chainsKg),
        durationSeconds: clearDurationSeconds
            ? const Value(null)
            : durationSeconds == null
            ? const Value.absent()
            : Value(durationSeconds),
        distanceM: clearDistanceM
            ? const Value(null)
            : distanceM == null
            ? const Value.absent()
            : Value(distanceM),
        calories: clearCalories
            ? const Value(null)
            : calories == null
            ? const Value.absent()
            : Value(calories),
      ),
    );
  }

  Future<void> deleteSet(int setId, {String? reason}) async {
    await _db.transaction(() async {
      final set = await (_db.select(
        _db.setEntries,
      )..where((s) => s.id.equals(setId))).getSingleOrNull();
      if (set != null && !set.isWarmup) {
        await WorkoutReportJournal(_db, _clock).forExercise(
          set.workoutExerciseId,
          'remove_set',
          details: {'setId': setId},
          reason: reason,
        );
      }
      await (_db.delete(
        _db.setAccessories,
      )..where((t) => t.setEntryId.equals(setId))).go();
      await (_db.delete(
        _db.setBands,
      )..where((t) => t.setEntryId.equals(setId))).go();
      await (_db.delete(_db.setEntries)..where((t) => t.id.equals(setId))).go();
    });
  }

  Future<List<SetBandData>> bandsForSet(int setId) {
    return (_db.select(
      _db.setBands,
    )..where((t) => t.setEntryId.equals(setId))).get();
  }

  Future<List<SetAccessoryData>> accessoriesForSet(int setId) {
    return (_db.select(
      _db.setAccessories,
    )..where((t) => t.setEntryId.equals(setId))).get();
  }

  Future<void> restoreSet(
    SetEntryData set, {
    List<SetBandData>? bands,
    List<SetAccessoryData>? accessories,
  }) async {
    await _db.transaction(() async {
      final newSetId = await _db
          .into(_db.setEntries)
          .insert(set.toCompanion(false), mode: InsertMode.insertOrReplace);
      // Undo removes the change event as well as restoring the row.
      final removed = await (_db.select(
        _db.workoutReportEvents,
      )..where((e) => e.kind.equals('remove_set'))).get();
      for (final event in removed) {
        if ((jsonDecode(event.detailJson) as Map)['setId'] == set.id) {
          await (_db.delete(
            _db.workoutReportEvents,
          )..where((e) => e.id.equals(event.id))).go();
        }
      }
      if (bands != null && bands.isNotEmpty) {
        for (final b in bands) {
          await _db
              .into(_db.setBands)
              .insert(
                b.copyWith(setEntryId: newSetId).toCompanion(false),
                mode: InsertMode.insertOrReplace,
              );
        }
      }
      if (accessories != null && accessories.isNotEmpty) {
        for (final a in accessories) {
          await _db
              .into(_db.setAccessories)
              .insert(
                a.copyWith(setEntryId: newSetId).toCompanion(false),
                mode: InsertMode.insertOrReplace,
              );
        }
      }
    });
  }

  // ── Performance lookups ────────────────────────────────────────────────

  /// All sets from the most recent *completed* session that included this exercise.
  /// Used for the "last time" hint shown under the active exercise card.
  Future<LastPerformanceSnapshot?> lastPerformanceSnapshotFor(
    int exerciseId, {
    String? equipmentVariant,
  }) async {
    final catalog = await (_db.select(
      _db.exerciseCatalog,
    )..where((t) => t.id.equals(exerciseId))).getSingleOrNull();
    final query =
        _db.select(_db.workoutExercises).join([
            innerJoin(
              _db.workoutSessions,
              _db.workoutSessions.id.equalsExp(_db.workoutExercises.sessionId),
            ),
          ])
          ..where(
            _db.workoutExercises.exerciseId.equals(exerciseId) &
                _db.workoutExercises.deletedAt.isNull() &
                _db.workoutSessions.deletedAt.isNull() &
                _db.workoutSessions.endedAt.isNotNull(),
          )
          ..orderBy([
            OrderingTerm.desc(_db.workoutSessions.startedAt),
            OrderingTerm.desc(_db.workoutExercises.id),
          ]);
    final candidates = await query.get();
    for (final row in candidates) {
      final we = row.readTable(_db.workoutExercises);
      final variant = isMachineAssistedPullup(catalog?.slug)
          ? 'machine_selectorized'
          : we.equipmentVariant ?? catalog?.modality;
      if (equipmentVariant != null && variant != equipmentVariant) continue;
      final sets =
          await (_db.select(_db.setEntries)
                ..where(
                  (t) =>
                      t.workoutExerciseId.equals(we.id) &
                      t.isCompleted.equals(true) &
                      t.deletedAt.isNull(),
                )
                ..orderBy([(t) => OrderingTerm.asc(t.setIndex)]))
              .get();
      if (sets.isEmpty) continue;
      return LastPerformanceSnapshot(equipmentVariant: variant, sets: sets);
    }
    return null;
  }

  Future<List<SetEntryData>> lastPerformanceFor(int exerciseId) async {
    return (await lastPerformanceSnapshotFor(exerciseId))?.sets ?? const [];
  }

  Future<Set<int>> getRecentExerciseIds() async {
    final recent =
        await (_db.selectOnly(_db.workoutExercises, distinct: true)
              ..addColumns([_db.workoutExercises.exerciseId])
              ..join([
                innerJoin(
                  _db.workoutSessions,
                  _db.workoutSessions.id.equalsExp(
                    _db.workoutExercises.sessionId,
                  ),
                ),
              ])
              ..where(_db.workoutSessions.endedAt.isNotNull())
              ..orderBy([
                OrderingTerm(
                  expression: _db.workoutSessions.startedAt,
                  mode: OrderingMode.desc,
                ),
              ])
              ..limit(50))
            .get();
    return recent
        .map((row) => row.read(_db.workoutExercises.exerciseId)!)
        .toSet();
  }

  /// Map of exerciseId -> number of times logged across all completed workouts.
  Future<Map<int, int>> getExerciseUsageCounts() async {
    final rows =
        await (_db.selectOnly(_db.workoutExercises)
              ..addColumns([
                _db.workoutExercises.exerciseId,
                _db.workoutExercises.id.count(),
              ])
              ..join([
                innerJoin(
                  _db.workoutSessions,
                  _db.workoutSessions.id.equalsExp(
                    _db.workoutExercises.sessionId,
                  ),
                ),
              ])
              ..where(_db.workoutSessions.endedAt.isNotNull())
              ..groupBy([_db.workoutExercises.exerciseId]))
            .get();

    return {
      for (final row in rows)
        row.read(_db.workoutExercises.exerciseId)!:
            row.read(_db.workoutExercises.id.count()) ?? 0,
    };
  }
}
