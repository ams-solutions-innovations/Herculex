import 'package:herculex/features/analytics/domain/training_snapshot.dart';
import 'package:herculex/features/workouts/domain/equipment_variants.dart';
import 'package:herculex/features/workouts/domain/logging_metric.dart';
import 'package:herculex/features/workouts/domain/one_rep_max.dart';
import 'package:herculex/features/workouts/domain/set_numbering.dart';
import 'package:herculex/features/workouts/domain/set_type.dart';

/// The number an exercise's progress is judged by.
enum ExerciseMeasure {
  /// Estimated one-rep max, for loaded rep work.
  e1rm,
  reps,
  duration,
  distance,
  calories;

  static ExerciseMeasure of(LoggingMetric metric, {bool assisted = false}) {
    // An assistance machine's load helps the lifter, so more of it is not
    // progress and no one-rep max can be estimated from it.
    if (metric.isRepBased && metric.isLoaded && !assisted) return e1rm;
    if (metric.has(SetField.reps)) return reps;
    if (metric.has(SetField.distance)) return distance;
    if (metric.has(SetField.calories)) return calories;
    if (metric.has(SetField.duration)) return duration;
    return reps;
  }
}

/// One set of a session, as the history table lists it.
class ExerciseSetLine {
  const ExerciseSetLine({
    required this.resolved,
    required this.label,
    required this.isWarmup,
    required this.isRecord,
    this.e1rmKg,
  });

  final ResolvedSet resolved;

  /// `W1` for warmups, `1`, `2`, … for working sets.
  final String label;
  final bool isWarmup;

  /// This is the set that made its session a personal record.
  final bool isRecord;
  final double? e1rmKg;
}

/// How a session's top set compares with the previous session's.
class TopSetChange {
  const TopSetChange({this.weightKg = 0, this.reps = 0, this.measure = 0});

  /// Difference in the load shown for the set. Takes precedence.
  final double weightKg;

  /// Difference in reps at the same load.
  final int reps;

  /// Difference in the measure, for exercises not scored by load.
  final double measure;

  /// 1 for better, -1 for worse, 0 for the same.
  int get direction {
    final value = weightKg != 0
        ? weightKg
        : reps != 0
        ? reps.toDouble()
        : measure;
    return value > 0
        ? 1
        : value < 0
        ? -1
        : 0;
  }
}

/// Everything done with the exercise in one workout.
class ExerciseSessionEntry {
  const ExerciseSessionEntry({
    required this.sessionId,
    required this.date,
    required this.workoutName,
    required this.equipmentVariant,
    required this.sets,
    required this.topSet,
    required this.workingSets,
    required this.total,
    required this.best,
    required this.heaviestKg,
    required this.isRecord,
    required this.isHeaviestEver,
    this.previous,
    this.change,
  });

  final int sessionId;
  final DateTime date;
  final String workoutName;
  final String equipmentVariant;

  /// In the order they were logged, warmups included.
  final List<ExerciseSetLine> sets;
  final ResolvedSet topSet;
  final int workingSets;

  /// Tonnage in kg for load-scored work, otherwise the sum of the measure.
  final double total;

  /// The session's best value of the measure; null when no set has one (only
  /// sets above twelve reps, which no 1RM is estimated from).
  final double? best;
  final double heaviestKg;
  final bool isRecord;

  /// Set a new heaviest load, which not every record does.
  final bool isHeaviestEver;
  final ExerciseSessionEntry? previous;
  final TopSetChange? change;
}

/// A standing record: the value, the set that made it and when.
class ExerciseRecord {
  const ExerciseRecord({required this.value, required this.date, this.set});

  final double value;
  final DateTime date;

  /// Null for records belonging to a whole session.
  final ResolvedSet? set;
}

/// One point of the trend chart.
class ProgressPoint {
  const ProgressPoint(this.date, this.value, {this.isRecord = false});

  final DateTime date;
  final double value;
  final bool isRecord;
}

/// The load a set is shown with: what was added or assisted for bodyweight
/// movements, otherwise the effective load.
double shownLoadKg(ResolvedSet set) =>
    set.exercise.supportsWeightedBodyweight ||
        isMachineAssistedPullup(set.exercise.slug)
    ? set.set.weightKg
    : set.effectiveKg;

double? _estimateE1rmKg(ResolvedSet set) {
  final isWeightedBw =
      set.exercise.supportsWeightedBodyweight ||
      set.equipmentVariant == 'weighted';
  final bw = set.set.bodyweightKg;
  if (isWeightedBw) {
    if (bw != null && bw > 0) {
      final totalE1rm = OneRepMax.estimate(
        weightKg: set.effectiveKg,
        reps: set.set.reps,
      );
      if (totalE1rm == null) return null;
      return totalE1rm - bw;
    }
    // Missing bodyweight snapshot: fall back to logged external load so we
    // never compare an external-only point against a BW+external point.
    return OneRepMax.estimate(weightKg: set.set.weightKg, reps: set.set.reps);
  }
  return OneRepMax.estimate(weightKg: set.effectiveKg, reps: set.set.reps);
}

double? measureOf(ResolvedSet set, ExerciseMeasure measure) {
  final value = switch (measure) {
    ExerciseMeasure.e1rm => _estimateE1rmKg(set),
    ExerciseMeasure.reps => set.countedReps.toDouble(),
    ExerciseMeasure.duration => set.set.durationSeconds?.toDouble(),
    ExerciseMeasure.distance => set.set.distanceM,
    ExerciseMeasure.calories => set.set.calories?.toDouble(),
  };
  return value == null || value <= 0 ? null : value;
}

/// Summary of one logged equipment/loading variation of an exercise.
class ExerciseVariantSummary {
  const ExerciseVariantSummary({
    required this.variant,
    required this.sessionCount,
    required this.bestSet,
    required this.measure,
    this.bestE1rmKg,
  });

  final String variant;
  final int sessionCount;
  final ResolvedSet bestSet;
  final ExerciseMeasure measure;
  final double? bestE1rmKg;
}

/// Summary of one non-standard [SetType] logged on an exercise.
class SpecialitySetSummary {
  const SpecialitySetSummary({
    required this.type,
    required this.setCount,
    required this.sessionCount,
    required this.bestSet,
    required this.total,
    this.bestE1rmKg,
  });

  final SetType type;
  final int setCount;
  final int sessionCount;
  final ResolvedSet bestSet;
  final double total;
  final double? bestE1rmKg;
}

/// The whole history of one exercise, worked out once for both the overview
/// and the history tab.
class ExerciseProgress {
  const ExerciseProgress._({
    required this.measure,
    required this.sessions,
    this.variants = const [],
    this.accessoryCombos = const [],
    this.specialitySets = const [],
    this.bestMeasure,
    this.heaviest,
    this.mostReps,
    this.bestSessionTotal,
  });

  /// Differences smaller than this are rounding noise, not progress.
  static const _epsilon = 0.01;

  final ExerciseMeasure measure;

  /// Newest first. Only finished workouts with at least one working set.
  final List<ExerciseSessionEntry> sessions;

  /// Distinct variations present in this history, ordered by most recent use.
  final List<ExerciseVariantSummary> variants;

  /// Distinct accessory combinations logged on this exercise (within the
  /// active variant filter, if any). `'Raw'` is ordered first when present.
  final List<String> accessoryCombos;

  /// Breakdown of non-standard working sets in [sessions], most frequent first.
  final List<SpecialitySetSummary> specialitySets;

  /// Total non-standard working sets in [sessions].
  int get specialitySetCount =>
      specialitySets.fold(0, (sum, s) => sum + s.setCount);

  /// Best estimated 1RM, or most reps, longest hold, … in a single set.
  final ExerciseRecord? bestMeasure;

  /// Only for load-scored work.
  final ExerciseRecord? heaviest;
  final ExerciseRecord? mostReps;
  final ExerciseRecord? bestSessionTotal;

  bool get isLoadScored => measure == ExerciseMeasure.e1rm;
  bool get isEmpty => sessions.isEmpty;

  int get workingSets =>
      sessions.fold(0, (sum, session) => sum + session.workingSets);

  double get grandTotal =>
      sessions.fold(0, (sum, session) => sum + session.total);

  /// [sets] may hold other exercises' sets; they are ignored. Warmups are
  /// listed in a session but count towards nothing.
  ///
  /// When [variant] is provided, only sets logged with that equipment variant
  /// are included. When [accessoryCombo] is provided, only sets matching that
  /// accessory combination (`'Raw'`, `'Belt'`, …) are included.
  static ExerciseProgress from(
    Iterable<ResolvedSet> sets, {
    required int exerciseId,
    required LoggingMetric metric,
    bool assisted = false,
    String? variant,
    String? accessoryCombo,
  }) {
    final measure = ExerciseMeasure.of(metric, assisted: assisted);
    final loadScored = measure == ExerciseMeasure.e1rm;

    final accessoryCounts = <String, int>{};
    final bySession = <int, List<ResolvedSet>>{};
    for (final set in sets) {
      if (set.exercise.id != exerciseId || set.session.endedAt == null) {
        continue;
      }
      if (variant != null && set.equipmentVariant != variant) {
        continue;
      }
      if (!set.set.isWarmup) {
        accessoryCounts[set.accessoryCombo] =
            (accessoryCounts[set.accessoryCombo] ?? 0) + 1;
      }
      if (accessoryCombo != null && set.accessoryCombo != accessoryCombo) {
        continue;
      }
      bySession.putIfAbsent(set.session.id, () => []).add(set);
    }
    final accessoryCombos = accessoryCounts.keys.toList()
      ..sort((a, b) {
        if (a == 'Raw') return -1;
        if (b == 'Raw') return 1;
        final byCount = accessoryCounts[b]!.compareTo(accessoryCounts[a]!);
        return byCount != 0 ? byCount : a.compareTo(b);
      });
    final ordered =
        bySession.values
            .where((rows) => rows.any((s) => !s.set.isWarmup))
            .toList()
          ..sort((a, b) {
            final byDate = a.first.session.startedAt.compareTo(
              b.first.session.startedAt,
            );
            return byDate != 0
                ? byDate
                : a.first.session.id.compareTo(b.first.session.id);
          });

    ExerciseRecord? bestMeasure;
    ExerciseRecord? heaviest;
    ExerciseRecord? mostReps;
    ExerciseRecord? bestTotal;
    final previousByVariant = <String, ExerciseSessionEntry>{};
    final variantSessions = <String, int>{};
    final variantBestSet = <String, ResolvedSet>{};
    final variantBestE1rm = <String, double>{};
    final specialitySetCounts = <SetType, int>{};
    final specialitySessionIds = <SetType, Set<int>>{};
    final specialityBestSet = <SetType, ResolvedSet>{};
    final specialityBestE1rm = <SetType, double>{};
    final specialityTotals = <SetType, double>{};
    final entries = <ExerciseSessionEntry>[];

    for (final rows in ordered) {
      rows.sort((a, b) {
        final byExercise = a.workoutExercise.orderIndex.compareTo(
          b.workoutExercise.orderIndex,
        );
        return byExercise != 0
            ? byExercise
            : a.set.setIndex.compareTo(b.set.setIndex);
      });
      final session = rows.first.session;
      final date = session.startedAt;
      final working = rows.where((s) => !s.set.isWarmup).toList();

      final topSet = working.reduce(
        (a, b) => _ranksAbove(b, a, measure) ? b : a,
      );
      final sessionVariant = topSet.equipmentVariant;
      final sessionMeasure = ExerciseMeasure.of(
        topSet.metric,
        assisted: assisted,
      );
      variantSessions[sessionVariant] =
          (variantSessions[sessionVariant] ?? 0) + 1;
      for (final set in working) {
        final currentBest = variantBestSet[sessionVariant];
        if (currentBest == null ||
            _ranksAbove(set, currentBest, sessionMeasure)) {
          variantBestSet[sessionVariant] = set;
        }
        if (sessionMeasure == ExerciseMeasure.e1rm) {
          final est = measureOf(set, ExerciseMeasure.e1rm);
          if (est != null &&
              (variantBestE1rm[sessionVariant] == null ||
                  est > variantBestE1rm[sessionVariant]!)) {
            variantBestE1rm[sessionVariant] = est;
          }
        }
        if (set.setType != SetType.standard) {
          final type = set.setType;
          specialitySetCounts[type] = (specialitySetCounts[type] ?? 0) + 1;
          specialitySessionIds.putIfAbsent(type, () => {}).add(session.id);
          specialityTotals[type] =
              (specialityTotals[type] ?? 0) +
              (loadScored ? set.tonnageKg : measureOf(set, measure) ?? 0);
          final currentSpecialityBest = specialityBestSet[type];
          if (currentSpecialityBest == null ||
              _ranksAbove(set, currentSpecialityBest, measure)) {
            specialityBestSet[type] = set;
          }
          if (loadScored) {
            final est = measureOf(set, ExerciseMeasure.e1rm);
            if (est != null &&
                (specialityBestE1rm[type] == null ||
                    est > specialityBestE1rm[type]!)) {
              specialityBestE1rm[type] = est;
            }
          }
        }
      }
      ResolvedSet? bestSet;
      double? best;
      for (final set in working) {
        final value = measureOf(set, measure);
        if (value != null && (best == null || value > best)) {
          best = value;
          bestSet = set;
        }
      }
      final heaviestKg = working
          .map(shownLoadKg)
          .fold<double>(0, (top, load) => load > top ? load : top);
      final total = working.fold<double>(
        0,
        (sum, set) =>
            sum + (loadScored ? set.tonnageKg : measureOf(set, measure) ?? 0),
      );

      // The first session sets the baseline; it beats nothing.
      final beatsBest =
          best != null &&
          bestMeasure != null &&
          best > bestMeasure.value + _epsilon;
      final beatsHeaviest =
          loadScored &&
          heaviest != null &&
          heaviestKg > heaviest.value + _epsilon;
      final recordSet = beatsBest
          ? bestSet
          : beatsHeaviest
          ? working.firstWhere((s) => shownLoadKg(s) == heaviestKg)
          : null;

      if (best != null &&
          (bestMeasure == null || best > bestMeasure.value + _epsilon)) {
        bestMeasure = ExerciseRecord(value: best, date: date, set: bestSet);
      }
      if (loadScored) {
        for (final set in working) {
          final load = shownLoadKg(set);
          if (load > 0 &&
              (heaviest == null || load > heaviest.value + _epsilon)) {
            heaviest = ExerciseRecord(value: load, date: date, set: set);
          }
        }
      }
      if (metric.has(SetField.reps)) {
        for (final set in working) {
          final reps = set.countedReps.toDouble();
          // The same count with more weight is the better record.
          if (reps > 0 &&
              (mostReps == null ||
                  reps > mostReps.value ||
                  (reps == mostReps.value &&
                      shownLoadKg(set) > shownLoadKg(mostReps.set!)))) {
            mostReps = ExerciseRecord(value: reps, date: date, set: set);
          }
        }
      }
      if (total > 0 &&
          (bestTotal == null || total > bestTotal.value + _epsilon)) {
        bestTotal = ExerciseRecord(value: total, date: date);
      }

      final numbers = numberSetFlags([for (final s in rows) s.set.isWarmup]);
      final previous = previousByVariant[sessionVariant];
      final entry = ExerciseSessionEntry(
        sessionId: session.id,
        date: date,
        workoutName: (session.name?.trim().isNotEmpty ?? false)
            ? session.name!.trim()
            : 'Workout',
        equipmentVariant: sessionVariant,
        sets: [
          for (var i = 0; i < rows.length; i++)
            ExerciseSetLine(
              resolved: rows[i],
              label: numbers[i].isWarmup ? 'W' : numbers[i].short,
              isWarmup: rows[i].set.isWarmup,
              isRecord: identical(rows[i], recordSet),
              e1rmKg: loadScored && !rows[i].set.isWarmup
                  ? measureOf(rows[i], ExerciseMeasure.e1rm)
                  : null,
            ),
        ],
        topSet: topSet,
        workingSets: working.length,
        total: total,
        best: best,
        heaviestKg: heaviestKg,
        isRecord: beatsBest || beatsHeaviest,
        isHeaviestEver: beatsHeaviest,
        previous: previous,
        change: previous == null
            ? null
            : _change(topSet, previous.topSet, sessionMeasure),
      );
      entries.add(entry);
      previousByVariant[sessionVariant] = entry;
    }

    final reversed = entries.reversed.toList();
    final seenVariants = <String>{};
    final variants = <ExerciseVariantSummary>[];
    for (final entry in reversed) {
      if (!seenVariants.add(entry.equipmentVariant)) continue;
      final bestSet = variantBestSet[entry.equipmentVariant]!;
      variants.add(
        ExerciseVariantSummary(
          variant: entry.equipmentVariant,
          sessionCount: variantSessions[entry.equipmentVariant] ?? 0,
          bestSet: bestSet,
          measure: ExerciseMeasure.of(bestSet.metric, assisted: assisted),
          bestE1rmKg: variantBestE1rm[entry.equipmentVariant],
        ),
      );
    }

    final specialitySets = [
      for (final type in specialitySetCounts.keys)
        SpecialitySetSummary(
          type: type,
          setCount: specialitySetCounts[type]!,
          sessionCount: specialitySessionIds[type]!.length,
          bestSet: specialityBestSet[type]!,
          total: specialityTotals[type] ?? 0,
          bestE1rmKg: specialityBestE1rm[type],
        ),
    ]..sort((a, b) => b.setCount.compareTo(a.setCount));

    return ExerciseProgress._(
      measure: measure,
      sessions: reversed,
      variants: variants,
      accessoryCombos: accessoryCombos,
      specialitySets: specialitySets,
      bestMeasure: bestMeasure,
      heaviest: heaviest,
      mostReps: mostReps,
      bestSessionTotal: bestTotal,
    );
  }

  static bool _ranksAbove(
    ResolvedSet a,
    ResolvedSet b,
    ExerciseMeasure measure,
  ) {
    if (measure == ExerciseMeasure.e1rm) {
      final load = shownLoadKg(a).compareTo(shownLoadKg(b));
      return load != 0 ? load > 0 : a.set.reps > b.set.reps;
    }
    final value = (measureOf(a, measure) ?? 0).compareTo(
      measureOf(b, measure) ?? 0,
    );
    return value != 0 ? value > 0 : shownLoadKg(a) > shownLoadKg(b);
  }

  static TopSetChange _change(
    ResolvedSet now,
    ResolvedSet before,
    ExerciseMeasure measure,
  ) {
    if (measure != ExerciseMeasure.e1rm) {
      return TopSetChange(
        measure:
            (measureOf(now, measure) ?? 0) - (measureOf(before, measure) ?? 0),
      );
    }
    final weight = shownLoadKg(now) - shownLoadKg(before);
    return weight.abs() > _epsilon
        ? TopSetChange(weightKg: weight)
        : TopSetChange(reps: now.set.reps - before.set.reps);
  }

  /// How much the best estimate has grown in the [window] before [now]. Null
  /// when there is nothing older to compare with, or nothing was gained.
  double? bestGainWithin(Duration window, DateTime now) {
    final current = bestMeasure?.value;
    if (current == null) return null;
    final cutoff = now.subtract(window);
    double? before;
    for (final session in sessions) {
      final best = session.best;
      if (best == null || !session.date.isBefore(cutoff)) continue;
      if (before == null || best > before) before = best;
    }
    if (before == null || current - before <= 0.05) return null;
    return current - before;
  }

  /// Chart points, oldest first, from [since] on. With [totals] each point is
  /// the session's total instead of its best set.
  List<ProgressPoint> series({DateTime? since, bool totals = false}) {
    var running = 0.0;
    final points = <ProgressPoint>[];
    for (final session in sessions.reversed) {
      final value = totals ? session.total : session.best;
      if (value == null || value <= 0) continue;
      final isRecord = totals
          ? running > 0 && value > running + _epsilon
          : session.isRecord;
      if (value > running) running = value;
      if (since != null && session.date.isBefore(since)) continue;
      points.add(ProgressPoint(session.date, value, isRecord: isRecord));
    }
    return points;
  }

  /// The workout this exercise shows up in most, for the history filter. Null
  /// when filtering by it would change nothing.
  String? get mostFrequentWorkoutName {
    final counts = <String, int>{};
    for (final session in sessions) {
      counts[session.workoutName] = (counts[session.workoutName] ?? 0) + 1;
    }
    if (counts.length < 2) return null;
    final top = counts.entries.reduce((a, b) => b.value > a.value ? b : a);
    return top.value > 1 ? top.key : null;
  }
}
