/// Legs and upper body as one number each.
library;

import 'dart:math' as math;

enum BodyRegion {
  legs('Legs', ['Quads', 'Hamstrings', 'Glutes', 'Calves']),
  upper('Upper body', [
    'Chest',
    'Back',
    'Lats',
    'Traps',
    'Front Delts',
    'Side Delts',
    'Rear Delts',
    'Biceps',
    'Triceps',
  ]);

  const BodyRegion(this.label, this.muscles);

  final String label;
  final List<String> muscles;
}

/// How many of a region's least recovered muscles make up its number.
const _weakest = 3;

/// The mean of the region's least recovered muscles: fresh ones must not hide
/// the ones that were trained, and one muscle alone must not decide.
int regionScore(Map<String, int> scores, BodyRegion region) {
  final sorted = [for (final m in region.muscles) scores[m] ?? 100]..sort();
  final count = math.min(_weakest, sorted.length);
  final sum = sorted.take(count).fold(0, (a, b) => a + b);
  return (sum / count).round();
}
