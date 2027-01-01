import 'package:herculex/data/local/database.dart';

/// The rest period a completed set earns.
class RestPlan {
  final int seconds;
  final String label;

  const RestPlan({required this.seconds, required this.label});
}

/// Fallback when neither the session row nor the catalog names a rest.
const kDefaultRestSeconds = 90;

/// `Off`, `45 s`, `2 min`, `2 min 30 s`.
String restLengthLabel(int seconds) {
  if (seconds <= 0) return 'Off';
  final minutes = seconds ~/ 60;
  final rest = seconds % 60;
  return [if (minutes > 0) '$minutes min', if (rest > 0) '$rest s'].join(' ');
}

/// How many sets of an exercise are done, and how many are still open.
typedef SetProgress = ({int done, int open});

/// Decides the rest after a set of [completed] is finished — the one rule
/// every completion path (exercise card, full-screen mode, notification,
/// bubble, watch) shares. `WorkoutLogic.rest(after:)` on the Apple Watch says
/// the same.
///
/// Inside a superset / tri-set / giant set the rest comes when the round is
/// over: while a partner is still a set behind, the lifter goes straight to
/// it and this returns `null`. Partners with fewer sets drop out of the round,
/// so the sets left over rest like any others.
///
/// [betweenSets] and [betweenExercises] are the lifter's switches. The rest
/// after the last open set of the exercise (or of its superset) is the one
/// between exercises.
RestPlan? restAfterCompletedSet({
  required WorkoutExerciseData completed,
  required List<WorkoutExerciseData> sessionExercises,
  required Map<int, SetProgress> progress,
  required String exerciseName,
  int? catalogDefaultRestSeconds,
  required int round,
  bool betweenSets = true,
  bool betweenExercises = true,
}) {
  final seconds =
      completed.targetRestSeconds ??
      catalogDefaultRestSeconds ??
      kDefaultRestSeconds;
  if (seconds <= 0) return null;

  SetProgress of(WorkoutExerciseData e) => progress[e.id] ?? (done: 0, open: 0);
  final group = completed.supersetGroup;
  final members = group == null
      ? [completed]
      : sessionExercises.where((e) => e.supersetGroup == group).toList();
  final done = of(completed).done;
  final isRoundOpen = members.any(
    (e) => e.id != completed.id && of(e).open > 0 && of(e).done < done,
  );
  if (isRoundOpen) return null;

  final hasOpenSets = members.any((e) => of(e).open > 0);
  if (!(hasOpenSets ? betweenSets : betweenExercises)) return null;
  if (members.length <= 1) {
    return RestPlan(seconds: seconds, label: exerciseName);
  }
  final groupLabel = switch (members.length) {
    2 => 'Superset',
    3 => 'Tri-Set',
    _ => 'Giant Set',
  };
  return RestPlan(seconds: seconds, label: '$groupLabel Rest (Round $round)');
}
