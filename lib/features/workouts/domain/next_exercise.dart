/// An exercise of a session, reduced to what picking the next one needs.
class ExerciseSlot {
  const ExerciseSlot({required this.id, this.supersetGroup});

  final int id;

  /// Same number across slots ⇒ superset. Null ⇒ standalone.
  final int? supersetGroup;
}

/// Index in [exercises] of the superset partner that is up after a set of
/// [current]: the next one in the round with open sets, [current] itself when
/// only it has some left. Null outside a superset, or when the superset is done.
int? nextInSuperset(
  List<ExerciseSlot> exercises,
  ExerciseSlot current,
  Map<int, bool> open,
) {
  final group = current.supersetGroup;
  if (group == null) return null;
  final mates = exercises.where((e) => e.supersetGroup == group).toList();
  final pos = mates.indexWhere((e) => e.id == current.id);
  for (var step = 1; step <= mates.length; step++) {
    final candidate = mates[(pos + step) % mates.length];
    if (open[candidate.id] == true) return exercises.indexOf(candidate);
  }
  return null;
}

/// Index in [exercises] of where the full-screen workout goes after a set of
/// [current] is completed, or null when nothing is left to do.
///
/// [open] says which exercises still have unfinished sets.
///
/// Supersets rotate through their exercises first, when [supersetAutoScroll]
/// is on. Otherwise the lifter stays on [current] until it is done, then
/// moves to the next exercise with open sets, wrapping round to skipped ones.
int? nextExerciseIndex(
  List<ExerciseSlot> exercises,
  ExerciseSlot current,
  Map<int, bool> open, {
  required bool supersetAutoScroll,
}) {
  final currentIdx = exercises.indexWhere((e) => e.id == current.id);
  if (current.supersetGroup != null && supersetAutoScroll) {
    final mate = nextInSuperset(exercises, current, open);
    if (mate != null) return mate;
  } else if (open[current.id] == true) {
    return currentIdx;
  }
  for (final i in [
    for (var i = currentIdx + 1; i < exercises.length; i++) i,
    for (var i = 0; i < currentIdx; i++) i,
  ]) {
    if (open[exercises[i].id] == true) return i;
  }
  return null;
}

/// Whether the lifter has just finished [current] and is leaving it for
/// [nextIndex]: the moment to show the "exercise done" screen. Hopping to a
/// superset partner is not leaving it, unless auto-scroll is off, which makes
/// every exercise its own.
bool exerciseFinishedHere(
  List<ExerciseSlot> exercises,
  ExerciseSlot current, {
  required int nextIndex,
  required bool currentHasOpenSets,
  required bool supersetAutoScroll,
}) {
  if (currentHasOpenSets) return false;
  final group = current.supersetGroup;
  return !supersetAutoScroll ||
      group == null ||
      exercises[nextIndex].supersetGroup != group;
}
