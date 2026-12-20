import 'package:herculex/features/nutrition/domain/alcohol_estimate.dart';

/// One logged food, as far as the alcohol summary needs to know it.
class AlcoholCandidate {
  const AlcoholCandidate({
    required this.name,
    required this.kcal,
    required this.proteinG,
    required this.carbsG,
    required this.fatG,
    this.microsJson,
  });

  final String name;
  final double kcal;
  final double proteinG;
  final double carbsG;
  final double fatG;
  final String? microsJson;
}

/// What one day's log says about alcohol: how much, how many drinks, what it
/// cost in calories, and the plain words for the user and the sleep note.
class AlcoholDaySummary {
  const AlcoholDaySummary({
    required this.grams,
    required this.kcal,
    required this.names,
    this.goalKcal,
  });

  /// One standard drink, as the estimate counts it.
  static const gramsPerDrink = 14.0;

  /// Nothing logged.
  static const none = AlcoholDaySummary(grams: 0, kcal: 0, names: []);

  final double grams;

  /// Calories of the alcoholic entries only.
  final double kcal;

  /// The alcoholic entries' names, once each, in the order logged.
  final List<String> names;

  /// The day's calorie goal, when one is set.
  final int? goalKcal;

  bool get hasAlcohol => grams > 0;

  /// Whole standard drinks, at least one once anything was logged.
  int get drinks =>
      hasAlcohol ? (grams / gramsPerDrink).round().clamp(1, 99) : 0;

  /// Reads a day's entries. Entries that are not alcohol are ignored.
  factory AlcoholDaySummary.from(
    Iterable<AlcoholCandidate> entries, {
    int? goalKcal,
  }) {
    var grams = 0.0;
    var kcal = 0.0;
    final names = <String>[];
    for (final e in entries) {
      final g = estimateAlcoholGrams(
        microsJson: e.microsJson,
        name: e.name,
        kcal: e.kcal,
        proteinG: e.proteinG,
        carbsG: e.carbsG,
        fatG: e.fatG,
      );
      if (g <= 0) continue;
      grams += g;
      kcal += e.kcal;
      if (e.name.isNotEmpty && !names.contains(e.name)) names.add(e.name);
    }
    if (grams <= 0) return AlcoholDaySummary.none;
    return AlcoholDaySummary(
      grams: grams,
      kcal: kcal,
      names: names,
      goalKcal: goalKcal,
    );
  }

  /// The note the check-in starts with: "2 drinks · ~300 kcal (Beer, Wine)".
  String get noteText {
    if (!hasAlcohol) return '';
    final n = drinks;
    final kcalPart = kcal > 0 ? ' · ~${_roundTo(kcal, 10)} kcal' : '';
    final what = names.isEmpty ? '' : ' (${names.take(3).join(', ')})';
    return '$n ${n == 1 ? 'drink' : 'drinks'}$kcalPart$what';
  }

  /// What it does, not softened: the calories against the goal, the water on
  /// the scale and the sleep.
  String get coachLine {
    if (!hasAlcohol) return '';
    final n = drinks;
    final goal = goalKcal;
    final share = goal != null && goal > 0 && kcal > 0
        ? ' That is ${(kcal / goal * 100).round()}% of your $goal kcal goal'
              ' with no protein in it.'
        : kcal > 0
        ? ' No protein in them.'
        : '';
    final kcalPart = kcal > 0
        ? '$n ${n == 1 ? 'drink' : 'drinks'} ≈ ${_roundTo(kcal, 10)} kcal.'
        : '$n ${n == 1 ? 'drink' : 'drinks'}.';
    return '$kcalPart$share '
        'Your body burns the alcohol before fat, so fat loss pauses for the '
        'night. Expect the scale to read a few hundred grams up for a day or '
        'two from water retention, not fat. Alcohol cuts deep and REM sleep, '
        'raises resting heart rate and lowers HRV, even when you fall asleep '
        'fast.';
  }

  static int _roundTo(double v, int step) => (v / step).round() * step;
}
