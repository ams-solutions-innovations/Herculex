import 'dart:math' as math;

import 'package:herculex/features/workouts/domain/one_rep_max.dart';

part 'calisthenics_progression/paths.part.dart';

/// Authored strength paths. Levels are local to a movement and apparatus;
/// grips, explosive skills and kipping are not interchangeable strength tests.
class CalisthenicsLevel {
  const CalisthenicsLevel(
    this.slug,
    this.variant,
    this.label, {
    this.min = 5,
    this.max = 8,
    this.seconds = false,
  });
  final String slug;
  final String variant;
  final String label;
  final int min;
  final int max;
  final bool seconds;

  bool get isBodyweight => variant == 'bodyweight';
  bool get isWeighted => variant == 'weighted';
  bool get isAssisted => variant == 'band' || variant == 'machine_selectorized';

  /// Rep-based unassisted bodyweight levels progress by AMRAP rather than a
  /// weighted rep range. Timed holds keep duration progression.
  bool get isAmrap => isBodyweight && !seconds;

  String get key => '$slug:$variant';
  String get prescription =>
      isAmrap ? '3 × AMRAP' : '3 × $min–$max${seconds ? ' s' : ' reps'}';
}

class CalisthenicsPath {
  const CalisthenicsPath(
    this.id,
    this.label,
    this.levels, {
    this.parallelSlugs = const [],
    this.prerequisites = const [],
  });
  final String id;
  final String label;
  final List<CalisthenicsLevel> levels;
  final List<String> parallelSlugs;
  final List<String> prerequisites;
  Set<String> get slugs => {...levels.map((l) => l.slug), ...parallelSlugs};
  double get weightedStartingLoadKg => id.startsWith('pull-up') ? 5 : 1.25;
  double get weightedLoadStepKg => id.startsWith('pull-up') ? 2.5 : 1.25;
}

/// Optional user overrides for the weighted level of a calisthenics path.
class CalisthenicsWeightedConfig {
  const CalisthenicsWeightedConfig({
    this.targetSets,
    this.repsMin,
    this.repsMax,
    this.loadStepKg,
    this.weeklyIncreasePct,
  });

  final int? targetSets;
  final int? repsMin;
  final int? repsMax;
  final double? loadStepKg;
  final double? weeklyIncreasePct;
}

CalisthenicsPath? calisthenicsPathFor(String? slug) {
  for (final path in calisthenicsPaths) {
    if (path.slugs.contains(slug) ||
        (path.id == 'pull-up-wide' &&
            slug == 'band-assisted-pull-up-wide-grip') ||
        (path.id == 'pull-up-neutral' &&
            slug == 'band-assisted-pull-up-neutral-grip') ||
        (path.id == 'dip' && slug == 'band-assisted-dip')) {
      return path;
    }
  }
  return null;
}

CalisthenicsLevel? calisthenicsLevelFor(String? slug, String? variant) {
  if (slug == 'band-assisted-dip') {
    slug = 'chest-dips';
    variant = 'band';
  } else if (slug == 'band-assisted-pull-up-wide-grip') {
    slug = 'pull-up-wide-grip';
    variant = 'band';
  } else if (slug == 'band-assisted-pull-up-neutral-grip') {
    slug = 'pull-up-neutral-grip';
    variant = 'band';
  }
  if (slug?.startsWith('assisted-pull-up-machine-') ?? false) {
    variant = 'machine_selectorized';
  }
  final path = calisthenicsPathFor(slug);
  for (final level in path?.levels ?? const <CalisthenicsLevel>[]) {
    if (level.slug == slug && level.variant == (variant ?? 'bodyweight')) {
      return level;
    }
  }
  return null;
}

class CalisthenicsSet {
  const CalisthenicsSet({
    required this.value,
    this.load = 0,
    this.rpe,
    this.assistance = '',
    this.standard = true,
  });
  final int value;
  final double load;
  final int? rpe;

  /// Stable band ID/count/mode signature, never estimated kilograms.
  final String assistance;
  final bool standard;
}

class CalisthenicsPerformance {
  const CalisthenicsPerformance({
    required this.sessionId,
    required this.at,
    required this.levelKey,
    required this.sets,
  });
  final int sessionId;
  final DateTime at;
  final String levelKey;
  final List<CalisthenicsSet> sets;
}

/// Independent recommendation for one specific level of a [CalisthenicsPath].
///
/// Weighted levels track load-based double progression strictly from weighted
/// history; bodyweight rep levels track AMRAP strictly from bodyweight history;
/// assisted levels track band/machine history toward strict reps.
class CalisthenicsLevelPlan {
  const CalisthenicsLevelPlan({
    required this.level,
    required this.isAmrap,
    required this.targetSets,
    required this.reason,
    this.targetReps,
    this.repsMin,
    this.repsMax,
    this.load = 0,
    this.lastReps = const [],
    this.hasHistory = false,
    this.progressedLoad = false,
    this.assistance = '',
  });

  final CalisthenicsLevel level;
  final bool isAmrap;
  final int targetSets;

  /// Target rep count (or seconds for holds); null for AMRAP sets.
  final int? targetReps;
  final int? repsMin;
  final int? repsMax;
  final double load;

  /// Completed standard set reps (or seconds) from the latest session at this
  /// exact level.
  final List<int> lastReps;
  final bool hasHistory;
  final bool progressedLoad;
  final String assistance;
  final String reason;

  int? get bestLastRep =>
      lastReps.isEmpty ? null : lastReps.reduce((a, b) => a > b ? a : b);

  String get lastRepsSummary => lastReps.join(', ');
}

class CalisthenicsRecommendation {
  const CalisthenicsRecommendation({
    required this.path,
    required this.current,
    required this.target,
    required this.ready,
    required this.successes,
    required this.value,
    required this.load,
    required this.reason,
    this.assistance = '',
    this.levelPlans = const {},
    int? currentValue,
  }) : _currentValue = currentValue;
  final CalisthenicsPath path;
  final CalisthenicsLevel current;
  final CalisthenicsLevel target;
  final bool ready;
  final int successes;
  final int value;
  final int? _currentValue;

  /// Target while staying on the current variation. Readiness alone does not
  /// add weight or make the current movement harder.
  int get currentValue => _currentValue ?? (ready ? current.max : value);
  final double load;
  final String reason;
  final String assistance;
  final Map<String, CalisthenicsLevelPlan> levelPlans;

  CalisthenicsLevelPlan? planFor(CalisthenicsLevel level) =>
      levelPlans[level.key];
}

class CalisthenicsProgression {
  static const historyDays = 42;
  static const requiredSets = 3;

  static String _fmtKg(double kg) {
    if (kg == kg.roundToDouble()) return kg.toInt().toString();
    final one = kg.toStringAsFixed(1);
    if (double.parse(one) == kg) return one;
    return kg.toStringAsFixed(2);
  }

  static List<CalisthenicsPerformance> _dedupeBySession(
    Iterable<CalisthenicsPerformance> entries,
  ) {
    final seen = <int>{};
    return [
      for (final p in entries)
        if (seen.add(p.sessionId)) p,
    ];
  }

  /// Independent per-level plans plus overall readiness for unlocking the next
  /// level in [path].
  ///
  /// - Weighted levels use classic 1-session double progression strictly on
  ///   weighted history (never reset or polluted by bodyweight sessions).
  /// - Rep-based bodyweight levels use AMRAP strictly on bodyweight history
  ///   (never inheriting weighted rep ranges).
  /// - Skill unlocks (e.g. Assisted → Strict, Strict → Weighted for the first
  ///   time) require two recent qualifying sessions at least 24h apart within
  ///   [historyDays] days.
  static CalisthenicsRecommendation recommend(
    CalisthenicsPath path,
    List<CalisthenicsPerformance> history,
    DateTime now, {
    double machineTransitionKg = 6,
    CalisthenicsWeightedConfig? weightedConfig,
  }) {
    final nonFuture = history.where((p) => !p.at.isAfter(now)).toList()
      ..sort((a, b) => b.at.compareTo(a.at));
    final recent = nonFuture
        .where((p) => now.difference(p.at).inDays < historyDays)
        .toList();

    final weightedLevel = path.levels.where((l) => l.isWeighted).firstOrNull;
    final hasWeightedHistory =
        weightedLevel != null &&
        nonFuture.any(
          (p) =>
              p.levelKey == weightedLevel.key &&
              p.sets.any((s) => s.standard && s.load >= 0),
        );

    final levelPlans = <String, CalisthenicsLevelPlan>{
      for (final level in path.levels)
        level.key: _planForLevel(
          path: path,
          level: level,
          nonFuture: nonFuture,
          hasWeightedHistory: hasWeightedHistory,
          weightedConfig: weightedConfig,
        ),
    };

    final own = recent
        .where((p) => path.levels.any((l) => l.key == p.levelKey))
        .toList();
    final current = own.isEmpty
        ? path.levels.first
        : path.levels.firstWhere((l) => l.key == own.first.levelKey);
    final currentPlan = levelPlans[current.key]!;

    // Weighted levels run classic 1-session double progression independently of
    // bodyweight/assisted readiness rules.
    if (current.isWeighted) {
      return CalisthenicsRecommendation(
        path: path,
        current: current,
        target: current,
        ready: false,
        successes: currentPlan.progressedLoad ? 1 : 0,
        value: currentPlan.targetReps ?? current.min,
        currentValue: currentPlan.targetReps ?? current.min,
        load: currentPlan.load,
        reason: currentPlan.reason,
        levelPlans: levelPlans,
      );
    }

    final matching = own.where((p) => p.levelKey == current.key).toList();
    // One performance per session; split exercise rows are never two successes.
    final last = _dedupeBySession(matching).take(2).toList();
    final sets = last.isEmpty
        ? <CalisthenicsSet>[]
        : last.first.sets.where((s) => s.standard).toList();
    final load = sets.isEmpty ? 0.0 : sets.first.load;
    final signature = sets.isEmpty ? '' : sets.first.assistance;
    bool qualifies(CalisthenicsPerformance p) =>
        p.sets
            .where(
              (s) =>
                  s.standard &&
                  s.value >= current.max &&
                  (s.rpe == null || s.rpe! <= 80) &&
                  s.load == load &&
                  s.assistance == signature &&
                  s.load >= 0 &&
                  (current.variant == 'band'
                      ? signature.contains(':assistance') && s.load == 0
                      : signature.isEmpty),
            )
            .length >=
        requiredSets;
    var successes = 0;
    if (last.isNotEmpty && qualifies(last.first)) {
      successes = 1;
      if (last.length == 2 &&
          qualifies(last[1]) &&
          last.first.at.difference(last[1].at) >= const Duration(hours: 24)) {
        successes = 2;
      }
    }
    final foundations = path.prerequisites.every(
      (slug) => recent.any(
        (p) =>
            p.levelKey == '$slug:bodyweight' &&
            p.sets
                    .where(
                      (s) =>
                          s.standard &&
                          s.value >= 5 &&
                          s.load == 0 &&
                          s.assistance.isEmpty &&
                          (s.rpe == null || s.rpe! <= 80),
                    )
                    .length >=
                requiredSets,
      ),
    );
    final index = path.levels.indexOf(current);
    final next = {'machine_selectorized', 'band'}.contains(current.variant)
        ? path.levels.where((l) => l.variant == 'bodyweight').firstOrNull
        : index + 1 < path.levels.length
        ? path.levels[index + 1]
        : null;
    // Someone who already trains Weighted is choosing Bodyweight intentionally
    // (AMRAP), not waiting to unlock Weighted at the starting load.
    final alreadyTrainsNextWeighted =
        next != null && next.isWeighted && hasWeightedHistory;
    final ready =
        successes == 2 &&
        foundations &&
        next != null &&
        !alreadyTrainsNextWeighted &&
        (current.variant != 'machine_selectorized' ||
            load <= machineTransitionKg);
    final target = ready ? next : current;
    final targetPlan = levelPlans[target.key]!;
    final weakest = sets.isEmpty
        ? current.min
        : sets.map((s) => s.value).reduce((a, b) => a < b ? a : b);
    final nextLoad = ready ? (target.isWeighted ? targetPlan.load : 0.0) : load;
    final cappedValue = (weakest + (current.seconds ? 2 : 1)).clamp(
      current.min,
      current.max,
    );
    final currentValue = sets.isEmpty
        ? current.min
        : current.seconds
        ? cappedValue
        : weakest > cappedValue
        ? weakest
        : cappedValue;
    final reason = ready
        ? 'Ready to try ${target.label}. Confirm controlled, pain-free full range before progressing.'
        : !foundations
        ? 'Build 3 × 5 strict ${path.prerequisites.join(' and ')} first. Keep practising assisted transitions.'
        : current.variant == 'band' && signature.isEmpty
        ? 'Log the assistance band on each set. Build reps, then try a lighter band before removing assistance.'
        : current.isAmrap
        ? (alreadyTrainsNextWeighted
              ? currentPlan.reason
              : 'AMRAP — push max controlled reps per set. Hit 3 × ${current.max}+ twice, at least 24h apart, with RPE ≤ 8 when logged to unlock ${next?.label ?? 'the next level'} ($successes/2).')
        : 'Build 3 × ${current.max}${current.seconds ? ' s' : ' reps'} twice, at least 24h apart, with the same setup and RPE ≤ 8 when logged ($successes/2).';
    return CalisthenicsRecommendation(
      path: path,
      current: current,
      target: target,
      ready: ready,
      successes: successes,
      value: ready ? (targetPlan.repsMin ?? target.min) : currentValue,
      currentValue: currentValue,
      load: nextLoad,
      reason: reason,
      assistance: signature,
      levelPlans: levelPlans,
    );
  }

  static CalisthenicsLevelPlan _planForLevel({
    required CalisthenicsPath path,
    required CalisthenicsLevel level,
    required List<CalisthenicsPerformance> nonFuture,
    required bool hasWeightedHistory,
    CalisthenicsWeightedConfig? weightedConfig,
  }) {
    final levelHistory = _dedupeBySession(
      nonFuture.where((p) => p.levelKey == level.key),
    );
    final latest = levelHistory.isEmpty ? null : levelHistory.first;
    final sets = latest == null
        ? const <CalisthenicsSet>[]
        : latest.sets.where((s) => s.standard).toList();
    final lastReps = [
      for (final s in sets)
        if (s.value > 0) s.value,
    ];

    if (level.isWeighted) {
      final reqSets = weightedConfig?.targetSets ?? requiredSets;
      final minReps = weightedConfig?.repsMin ?? level.min;
      final maxReps = weightedConfig?.repsMax ?? level.max;
      final stepKg = weightedConfig?.loadStepKg ?? path.weightedLoadStepKg;
      final weeklyPct = weightedConfig?.weeklyIncreasePct ?? 0;

      final loadedSets = sets.where((s) => s.load >= 0).toList();
      if (loadedSets.isEmpty) {
        final startLoad = path.weightedStartingLoadKg;
        return CalisthenicsLevelPlan(
          level: level,
          isAmrap: false,
          targetSets: reqSets,
          targetReps: minReps,
          repsMin: minReps,
          repsMax: maxReps,
          load: startLoad,
          reason:
              'Double progression: start at +${_fmtKg(startLoad)} kg for $reqSets × $minReps–$maxReps reps. Hit $maxReps reps on all $reqSets sets to add ${_fmtKg(stepKg)} kg.',
        );
      }

      final topLoad = loadedSets.map((s) => s.load).reduce(math.max);
      final atTopLoad = loadedSets.where((s) => s.load >= topLoad).toList();
      final qualifying = atTopLoad.where((s) => s.value >= maxReps).length;
      if (qualifying >= reqSets) {
        final nextLoad = weeklyPct > 0
            ? math.max(
                topLoad + stepKg,
                roundToNearest(topLoad * (1 + weeklyPct / 100), stepKg),
              )
            : topLoad + stepKg;
        return CalisthenicsLevelPlan(
          level: level,
          isAmrap: false,
          targetSets: reqSets,
          targetReps: minReps,
          repsMin: minReps,
          repsMax: maxReps,
          load: nextLoad,
          lastReps: lastReps,
          hasHistory: true,
          progressedLoad: true,
          reason:
              'Hit $reqSets × $maxReps reps at +${_fmtKg(topLoad)} kg — add ${_fmtKg(nextLoad - topLoad)} kg (+${_fmtKg(nextLoad)} kg) and rebuild from $minReps reps.',
        );
      }
      final weakest = atTopLoad.map((s) => s.value).reduce(math.min);
      final nextReps = (weakest + 1).clamp(minReps, maxReps);
      return CalisthenicsLevelPlan(
        level: level,
        isAmrap: false,
        targetSets: reqSets,
        targetReps: nextReps,
        repsMin: minReps,
        repsMax: maxReps,
        load: topLoad,
        lastReps: lastReps,
        hasHistory: true,
        reason:
            'Double progression at +${_fmtKg(topLoad)} kg: build all $reqSets sets to $maxReps reps before adding ${_fmtKg(stepKg)} kg.',
      );
    }

    if (level.isAmrap) {
      final index = path.levels.indexOf(level);
      final nextLevel = index + 1 < path.levels.length
          ? path.levels[index + 1]
          : null;
      final reason =
          nextLevel != null && nextLevel.isWeighted && hasWeightedHistory
          ? 'Bodyweight AMRAP — push max controlled reps per set, tracked independently from weighted.'
          : nextLevel != null
          ? 'Bodyweight AMRAP — go for max controlled reps per set. Hit $requiredSets × ${level.max}+ twice to unlock ${nextLevel.label}.'
          : 'Bodyweight AMRAP — beat your previous reps per set with controlled full range.';
      return CalisthenicsLevelPlan(
        level: level,
        isAmrap: true,
        targetSets: requiredSets,
        lastReps: lastReps,
        hasHistory: lastReps.isNotEmpty,
        reason: reason,
      );
    }

    // Assisted (band / machine) and timed holds.
    final load = sets.isEmpty ? 0.0 : sets.first.load;
    final signature = sets.isEmpty ? '' : sets.first.assistance;
    final weakest = sets.isEmpty
        ? level.min
        : sets.map((s) => s.value).reduce(math.min);
    final nextVal = sets.isEmpty
        ? level.min
        : (weakest + (level.seconds ? 2 : 1)).clamp(level.min, level.max);
    final reason = level.seconds
        ? 'Build $requiredSets × ${level.max} s with controlled form.'
        : level.variant == 'band' && signature.isEmpty
        ? 'Log the assistance band on each set. Build reps, then try a lighter band before removing assistance.'
        : 'Build $requiredSets × ${level.max} reps twice, at least 24h apart, with the same setup to progress.';
    return CalisthenicsLevelPlan(
      level: level,
      isAmrap: false,
      targetSets: requiredSets,
      targetReps: nextVal,
      repsMin: level.min,
      repsMax: level.max,
      load: load,
      lastReps: lastReps,
      hasHistory: sets.isNotEmpty,
      assistance: signature,
      reason: reason,
    );
  }
}
