/// Which Labs results are shown before "Show all".
library;

import 'package:herculex/features/labs/domain/labs_models.dart';

/// Results of each category shown up front.
const labsPerCategory = 3;

/// A change that prints as ±0.0.
bool _isFlat(LabsFinding f) => f.delta != null && f.delta!.abs() < 0.05;

/// [findings] with what moved first, then what did not, then what has nothing
/// to compare yet, then what has nothing logged. The order within each is kept.
List<LabsFinding> movedFirst(List<LabsFinding> findings) {
  int rank(LabsFinding f) {
    if (f.points.isEmpty) return 3;
    if (f.delta == null) return 2;
    return _isFlat(f) ? 1 : 0;
  }

  return [
    for (var r = 0; r < 4; r++)
      for (final f in findings)
        if (rank(f) == r) f,
  ];
}

/// The best [perCategory] results of every category that has something logged,
/// a category's results kept together.
List<LabsFinding> headlineFindings(
  List<LabsFinding> findings, {
  int perCategory = labsPerCategory,
}) {
  final byCategory = <LabsCategory, List<LabsFinding>>{};
  for (final f in movedFirst(findings)) {
    if (f.points.isEmpty) continue;
    final of = byCategory.putIfAbsent(f.category, () => []);
    if (of.length < perCategory) of.add(f);
  }
  return [for (final of in byCategory.values) ...of];
}
