/// What the next workout with an exercise will aim for.
class NextSessionPreview {
  const NextSessionPreview({
    required this.sets,
    required this.basis,
    this.weightKg,
    this.reps,
    this.isAssistance = false,
  });

  final int sets;

  /// What the target follows, e.g. `Double progression` or the goal's name.
  final String basis;
  final double? weightKg;
  final int? reps;

  /// [weightKg] is assistance rather than load.
  final bool isAssistance;
}
