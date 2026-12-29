/// What "Keep in routine" on the watch adds to a routine. There is no way to
/// express a removal: skipped sets and removed exercises stay as planned.
class RoutineKeep {
  const RoutineKeep({
    this.added = const [],
    this.swapped = const [],
    this.extraSets = const {},
  });

  final List<KeptExercise> added;
  final List<KeptSwap> swapped;

  /// Catalogue exercise id to how many sets it gained.
  final Map<int, int> extraSets;

  bool get isEmpty => added.isEmpty && swapped.isEmpty && extraSets.isEmpty;
}

class KeptExercise {
  const KeptExercise({
    required this.exerciseId,
    required this.sets,
    this.equipmentVariant,
  });

  final int exerciseId;
  final List<KeptSet> sets;
  final String? equipmentVariant;
}

class KeptSwap {
  const KeptSwap({required this.from, required this.to, this.equipmentVariant});

  final int from;
  final int to;
  final String? equipmentVariant;
}

class KeptSet {
  const KeptSet({
    required this.weightKg,
    required this.reps,
    this.setType = 'standard',
    this.isWarmup = false,
  });

  final double weightKg;
  final int reps;
  final String setType;
  final bool isWarmup;
}

/// What a finished workout could add to the routine it started from.
class PendingRoutineKeep {
  const PendingRoutineKeep({
    required this.templateId,
    required this.templateName,
    required this.keep,
    required this.names,
  });

  final int templateId;
  final String templateName;
  final RoutineKeep keep;

  /// Catalogue exercise id to its name, for every exercise in [keep].
  final Map<int, String> names;
}
