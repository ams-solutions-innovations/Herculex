/// Deciding, pair by pair, what a Hevy import does to the Apple Health
/// summaries it describes in full.
///
/// Pure Dart: no Flutter, no Drift. The repository finds the summaries and
/// carries out the result; the review screen only collects the choices.
library;

import 'package:herculex/features/workout_import/domain/health_workout.dart';
import 'package:herculex/features/workout_import/domain/imported_workout.dart';

/// What to do with one pair.
enum ReplaceChoice {
  /// Import the full workout and delete the health summary.
  replace('Replace'),

  /// Import the full workout and keep the health summary too.
  keepBoth('Keep both'),

  /// Import nothing for this pair and keep the health summary.
  skip('Skip');

  final String label;
  const ReplaceChoice(this.label);
}

/// How much of a health summary a workout must cover to be its replacement.
const replaceMinOverlapShare = 0.5;

/// A workout that Apple Health or Health Connect recorded without its sets,
/// as the review shows it.
class HealthSummary {
  /// The local session row. Replacing deletes it.
  final int sessionId;
  final String title;
  final DateTime startedAt;
  final DateTime endedAt;
  final int? caloriesKcal;

  const HealthSummary({
    required this.sessionId,
    required this.title,
    required this.startedAt,
    required this.endedAt,
    this.caloriesKcal,
  });
}

/// A health summary and the imported workout that describes it in full.
class ReplacePair {
  final HealthSummary summary;
  final ImportedWorkout replacement;

  const ReplacePair({required this.summary, required this.replacement});
}

/// Each of [summaries] with the one of [workouts] covering most of it, oldest
/// summary first. A summary no workout covers by [replaceMinOverlapShare] has
/// no pair and is left alone.
List<ReplacePair> pairReplacements(
  List<HealthSummary> summaries,
  List<ImportedWorkout> workouts,
) {
  final pairs = <ReplacePair>[];
  for (final summary in summaries) {
    ImportedWorkout? best;
    var bestShare = 0.0;
    for (final workout in workouts) {
      final share = overlapShare(
        summary.startedAt,
        summary.endedAt,
        workout.startedAt,
        workout.endedAt,
      );
      if (share >= replaceMinOverlapShare && share > bestShare) {
        best = workout;
        bestShare = share;
      }
    }
    if (best != null) {
      pairs.add(ReplacePair(summary: summary, replacement: best));
    }
  }
  pairs.sort((a, b) => a.summary.startedAt.compareTo(b.summary.startedAt));
  return List.unmodifiable(pairs);
}

/// What the import does once every choice is in.
class ReplaceResolution {
  /// The workouts to write, in the order of the file.
  final List<ImportedWorkout> toImport;

  /// Local session ids of the health summaries to delete.
  final Set<int> sessionsToDelete;

  /// Workouts left out because every pair they belong to was skipped.
  final int skippedWorkouts;

  const ReplaceResolution({
    required this.toImport,
    required this.sessionsToDelete,
    required this.skippedWorkouts,
  });
}

/// Applies [choices], keyed by [HealthSummary.sessionId], to [pairs].
///
/// A pair with no choice is replaced, which is what an import did before it
/// asked. A workout is imported unless it is in at least one pair and every
/// pair it is in was skipped; a workout in no pair is always imported.
ReplaceResolution resolveReplacements({
  required List<ImportedWorkout> fresh,
  required List<ReplacePair> pairs,
  required Map<int, ReplaceChoice> choices,
}) {
  ReplaceChoice choiceFor(ReplacePair pair) =>
      choices[pair.summary.sessionId] ?? ReplaceChoice.replace;

  final toDelete = <int>{
    for (final pair in pairs)
      if (choiceFor(pair) == ReplaceChoice.replace) pair.summary.sessionId,
  };

  final toImport = <ImportedWorkout>[];
  var skipped = 0;
  for (final workout in fresh) {
    final its = [
      for (final pair in pairs)
        if (identical(pair.replacement, workout)) pair,
    ];
    final allSkipped =
        its.isNotEmpty && its.every((p) => choiceFor(p) == ReplaceChoice.skip);
    if (allSkipped) {
      skipped++;
    } else {
      toImport.add(workout);
    }
  }
  return ReplaceResolution(
    toImport: List.unmodifiable(toImport),
    sessionsToDelete: Set.unmodifiable(toDelete),
    skippedWorkouts: skipped,
  );
}
