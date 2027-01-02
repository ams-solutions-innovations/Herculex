/// Buckets [rows] into the units they move as: one exercise, or a whole
/// superset at the place of its first member.
List<List<T>> supersetUnits<T>(List<T> rows, int? Function(T) groupOf) {
  final units = <List<T>>[];
  final unitOfGroup = <int, List<T>>{};
  for (final row in rows) {
    final group = groupOf(row);
    final started = unitOfGroup[group];
    if (started != null) {
      started.add(row);
      continue;
    }
    final unit = [row];
    units.add(unit);
    if (group != null) unitOfGroup[group] = unit;
  }
  return units;
}
