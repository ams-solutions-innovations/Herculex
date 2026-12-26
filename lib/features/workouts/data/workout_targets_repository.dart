import 'dart:convert';
import 'package:drift/drift.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/workouts/data/calisthenics_progression_repository.dart';
import 'package:herculex/features/workouts/data/own_one_rep_max.dart';
import 'package:herculex/features/workouts/data/planned_session_resolver.dart';
import 'package:herculex/features/workouts/data/workouts_repository.dart';
import 'package:herculex/features/workouts/domain/calisthenics_progression.dart';
import 'package:herculex/features/workouts/domain/equipment_variants.dart';
import 'package:herculex/features/workouts/domain/logging_metric.dart';
import 'package:herculex/features/workouts/domain/next_session_preview.dart';
import 'package:herculex/features/workouts/domain/progression_engine.dart';
import 'package:herculex/features/workouts/domain/workout_target_resolver.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Per-exercise hardware preferences; no database/schema change is needed.
class AssistanceSettings {
  const AssistanceSettings({this.stepKg = 2.5, this.transitionKg = 6});
  final double stepKg, transitionKg;
  static AssistanceSettings read(SharedPreferences prefs, int exerciseId) =>
      AssistanceSettings(
        stepKg: prefs.getDouble('assistance_step_$exerciseId') ?? 2.5,
        transitionKg: prefs.getDouble('assistance_transition_$exerciseId') ?? 6,
      );
  Future<void> save(SharedPreferences prefs, int exerciseId) async {
    await prefs.setDouble('assistance_step_$exerciseId', stepKg);
    await prefs.setDouble('assistance_transition_$exerciseId', transitionKg);
  }
}

/// Per-exercise weighted calisthenics load increment (e.g. 1.25 / 2.5 / 5 kg).
/// Stored in SharedPreferences so no database/schema migration is needed.
class WeightedProgressionSettings {
  const WeightedProgressionSettings({required this.stepKg});
  final double stepKg;

  static double? readStepKg(SharedPreferences prefs, int exerciseId) =>
      prefs.getDouble('weighted_step_$exerciseId');

  static Future<void> saveStepKg(
    SharedPreferences prefs,
    int exerciseId,
    double stepKg,
  ) => prefs.setDouble('weighted_step_$exerciseId', stepKg);

  static Future<void> clear(SharedPreferences prefs, int exerciseId) =>
      prefs.remove('weighted_step_$exerciseId');
}

extension SetValuePresence on SetEntryData {
  bool get hasEnteredWeight {
    if (weightKg != 0) return true;
    try {
      return (jsonDecode(setTypeMetaJson ?? '{}')
              as Map)['weightExplicitlyEntered'] ==
          true;
    } catch (_) {
      return false;
    }
  }
}

WorkoutTargetSet targetSetFromRow(SetEntryData row, {String assistance = ''}) {
  var automatic = false;
  double? relative;
  try {
    final meta = jsonDecode(row.setTypeMetaJson ?? '{}') as Map;
    automatic = meta['automaticWarmup'] == true;
    relative = (meta['relativeToTopSetMin'] as num?)?.toDouble();
  } catch (_) {
    /* Old/user-authored metadata is not an automatic ramp. */
  }
  return WorkoutTargetSet(
    id: row.id,
    weightKg: row.weightKg,
    reps: row.reps,
    rpeX10: row.rpeX10,
    bodyweightKg: row.bodyweightKg,
    completed: row.isCompleted,
    warmup: row.isWarmup,
    type: row.setType,
    repsMin: row.plannedRepsMin,
    repsMax: row.plannedRepsMax,
    plannedWeightKg: row.plannedWeightKg,
    targetRpeX10: row.plannedRpeX10,
    percentOf1Rm: row.plannedPercentOf1Rm,
    assistance: assistance,
    automaticWarmup: automatic,
    relativeToTopSet: relative,
    intent: row.plannedIntent,
  );
}

class WorkoutTargetsRepository {
  WorkoutTargetsRepository(this._db, this._clock, this._prefs);
  final AppDatabase _db;
  final Clock _clock;
  final SharedPreferences _prefs;

  Stream<Map<int, WorkoutTarget>> watch(
    int workoutExerciseId,
    ProgressionGoal goal, {
    bool nextMode = true,
  }) => _db
      .customSelect(
        'SELECT 1',
        readsFrom: {
          _db.setEntries,
          _db.workoutExercises,
          _db.workoutSessions,
          _db.exerciseProgressions,
          _db.setBands,
          _db.exerciseCatalog,
        },
      )
      .watch()
      .asyncMap((_) async {
        final we = await (_db.select(
          _db.workoutExercises,
        )..where((t) => t.id.equals(workoutExerciseId))).getSingleOrNull();
        if (we == null) return <int, WorkoutTarget>{};
        final exercise = await (_db.select(
          _db.exerciseCatalog,
        )..where((t) => t.id.equals(we.exerciseId))).getSingle();
        final sets = await WorkoutsRepository(
          _db,
          _clock,
        ).watchSetsForWorkoutExercise(we.id).first;
        return resolve(
          exercise: exercise,
          workoutExercise: we,
          sets: sets,
          goal: goal,
          nextMode: nextMode,
        );
      });

  /// The targets a workout started now would show for [exercise], repeating
  /// the shape of its last working sets. Null when there are none to build on.
  Future<NextSessionPreview?> previewNextSession(
    ExerciseCatalogData exercise, {
    required String equipmentVariant,
    ProgressionGoal goal = ProgressionGoal.muscleGain,
  }) async {
    final assisted = isMachineAssistedPullup(exercise.slug);
    final variant = assisted ? 'machine_selectorized' : equipmentVariant;
    final prior = await WorkoutsRepository(
      _db,
      _clock,
    ).lastPerformanceSnapshotFor(exercise.id, equipmentVariant: variant);
    final working = [
      for (final s in prior?.sets ?? const <SetEntryData>[])
        if (!s.isWarmup && s.setType == 'standard') s,
    ];
    if (working.isEmpty) return null;
    final override = await (_db.select(
      _db.exerciseProgressions,
    )..where((t) => t.exerciseId.equals(exercise.id))).getSingleOrNull();
    final custom = (override?.enabled ?? false) ? override : null;
    final count = custom?.targetSets ?? working.length;
    if (count < 1) return null;
    final plan = PlannedExerciseSnapshot(
      exerciseId: exercise.id,
      orderIndex: 0,
      restSeconds: exercise.defaultRestSeconds,
      slotRole: 'main',
      trainingMethod: 'straight_sets',
      why: '',
      equipmentVariant: variant,
      allowsAdvancedTechniques: false,
      sets: [
        for (var i = 0; i < count; i++)
          PlannedSetSnapshot(
            index: i,
            repsMin: null,
            repsMax: null,
            isWarmup: false,
            setType: 'standard',
            intent: 'rir2',
          ),
      ],
    );
    final targets = await resolve(
      exercise: exercise,
      workoutExercise: plan.targetExercise,
      sets: plan.targetRows,
      goal: goal,
    );
    final first = targets[plan.targetRows.first.id];
    if (first == null || (!first.isAmrap && first.reps == null)) return null;
    final isWeightedCalisthenics =
        variant == 'weighted' &&
        (exercise.supportsWeightedBodyweight ||
            calisthenicsLevelFor(exercise.slug, variant) != null);
    return NextSessionPreview(
      sets: count,
      basis: first.isAmrap
          ? 'AMRAP'
          : switch (custom?.progressionModel) {
              null =>
                isWeightedCalisthenics ? 'Double progression' : goal.label,
              'double' => 'Double progression',
              'linear' => 'Linear progression',
              _ => 'Your progression',
            },
      weightKg: first.weightKg,
      reps: first.reps,
      isAssistance: first.isAssistance,
      isAmrap: first.isAmrap,
    );
  }

  Future<Map<int, WorkoutTarget>> resolve({
    required ExerciseCatalogData exercise,
    required WorkoutExerciseData workoutExercise,
    required List<SetEntryData> sets,
    ProgressionGoal goal = ProgressionGoal.muscleGain,
    bool nextMode = true,
  }) async {
    final variant = isMachineAssistedPullup(exercise.slug)
        ? 'machine_selectorized'
        : workoutExercise.equipmentVariant ?? exercise.modality;
    final prior = await WorkoutsRepository(
      _db,
      _clock,
    ).lastPerformanceSnapshotFor(exercise.id, equipmentVariant: variant);
    final history = prior?.sets ?? <SetEntryData>[];
    final allIds = [...sets, ...history].map((s) => s.id).toList();
    final bands = allIds.isEmpty
        ? <SetBandData>[]
        : await (_db.select(
                _db.setBands,
              )..where((t) => t.setEntryId.isIn(allIds) & t.deletedAt.isNull()))
              .get();
    String signature(int id) {
      final parts =
          bands
              .where((b) => b.setEntryId == id)
              .map((b) => '${b.bandId}:${b.count}:${b.mode}')
              .toList()
            ..sort();
      return parts.join('|');
    }

    final override = await (_db.select(
      _db.exerciseProgressions,
    )..where((t) => t.exerciseId.equals(exercise.id))).getSingleOrNull();
    final enabled = override != null && override.enabled;
    final metric = effectiveLoggingMetric(
      exercise: exercise,
      equipmentVariant: variant,
    );
    final assisted = isMachineAssistedPullup(exercise.slug);
    final path = exercise.isCustom ? null : calisthenicsPathFor(exercise.slug);
    final level = calisthenicsLevelFor(exercise.slug, variant);
    final isAmrap = isBodyweightAmrapVariant(
      exercise: exercise,
      equipmentVariant: variant,
    );
    final isWeightedCalisthenics =
        variant == 'weighted' &&
        !assisted &&
        (level != null || exercise.supportsWeightedBodyweight);
    final config = AssistanceSettings.read(_prefs, exercise.id);
    final customWeightedStep = WeightedProgressionSettings.readStepKg(
      _prefs,
      exercise.id,
    );
    final weightedStep =
        customWeightedStep ??
        path?.weightedLoadStepKg ??
        ProgressionEngine.barbellStepKg;
    final settings = WorkoutTargetSettings(
      goal: enabled
          ? ProgressionGoal.values.firstWhere(
              (g) => g.name == override.goal,
              orElse: () => goal,
            )
          : goal,
      model: isAmrap
          ? 'linear'
          : enabled
          ? override.progressionModel
          : (isWeightedCalisthenics ? 'double' : 'linear'),
      weeklyPct: isAmrap
          ? null
          : enabled
          ? override.weeklyIncreasePct
          : (isWeightedCalisthenics ? 0.0 : null),
      targetSets: isAmrap
          ? null
          : enabled
          ? override.targetSets
          : level == null
          ? null
          : CalisthenicsProgression.requiredSets,
      repsMin: isAmrap
          ? null
          : enabled
          ? override.targetRepsMin
          : level?.min,
      repsMax: isAmrap
          ? null
          : enabled
          ? override.targetRepsMax
          : level?.max,
      stepKg: assisted
          ? config.stepKg
          : (isWeightedCalisthenics ? weightedStep : null),
      startingLoadKg: isWeightedCalisthenics
          ? (path?.weightedStartingLoadKg ?? ProgressionEngine.barbellStepKg)
          : null,
      assisted: assisted,
      repOnly: !metric.has(SetField.weight),
      amrap: isAmrap,
      method: workoutExercise.plannedTrainingMethod,
      nextMode: nextMode,
      repBased: metric.isRepBased,
      ownOneRepMaxKg: OwnOneRepMaxes.read(_prefs).of(exercise),
    );
    final resolved = WorkoutTargetResolver.resolve(
      sets: sets
          .map((s) => targetSetFromRow(s, assistance: signature(s.id)))
          .toList(),
      history: history
          .map((s) => targetSetFromRow(s, assistance: signature(s.id)))
          .toList(),
      equipment: variant,
      settings: settings,
    );
    final result = {
      for (var i = 0; i < sets.length; i++) sets[i].id: resolved[i],
    };
    // Band-assisted calisthenics needs exact band-signature matching.
    // Bodyweight AMRAP and Weighted double progression are already resolved
    // directly above from their own variant-isolated history.
    if (path != null &&
        !assisted &&
        nextMode &&
        level != null &&
        level.variant == 'band' &&
        !level.seconds) {
      final rec = (await CalisthenicsProgressionRepository(
        _db,
        _clock,
      ).recommendations())[path.id];
      if (rec != null && rec.current.key == level.key) {
        final ordinals = <String, int>{};
        for (final set in sets.where(
          (s) => !s.isWarmup && s.setType == 'standard',
        )) {
          final assistance = signature(set.id);
          final ordinal = ordinals[assistance] ?? 0;
          ordinals[assistance] = ordinal + 1;
          if (set.plannedRepsMin != null ||
              result[set.id]?.source == WorkoutTargetSource.adaptation) {
            continue;
          }
          if (signature(set.id) != rec.assistance) {
            result[set.id] = WorkoutTarget(
              reps: level.min,
              source: WorkoutTargetSource.prescription,
              reason:
                  'Log this assistance band to establish a comparable baseline',
            );
            continue;
          }
          var reps = rec.currentValue;
          final comparable = history
              .where(
                (s) =>
                    !s.isWarmup &&
                    s.setType == 'standard' &&
                    signature(s.id) == assistance,
              )
              .toList();
          final previous = comparable.isEmpty
              ? null
              : comparable[ordinal < comparable.length
                    ? ordinal
                    : comparable.length - 1];
          if (previous != null && previous.reps > reps) {
            reps = previous.reps;
          }
          result[set.id] = WorkoutTarget(
            reps: reps,
            source: WorkoutTargetSource.progression,
            reason: rec.reason,
          );
        }
      }
    }
    return result;
  }
}
