import 'package:intl/intl.dart';

/// One weigh-in as the health store holds it.
class HealthWeightSample {
  const HealthWeightSample({required this.at, required this.kg});

  final DateTime at;
  final double kg;
}

/// Weights outside this range are a mistyped entry or another unit.
const _minKg = 20.0;
const _maxKg = 300.0;

/// Which health weigh-ins become Herculex bodyweight entries, keyed by day
/// (`yyyy-MM-dd`, local time): the newest sample of each day, for days that
/// have no entry yet, with the time of that sample. What the user logged, or
/// removed, stays as it is.
Map<String, ({double kg, DateTime at})> healthWeightsToImport({
  required List<HealthWeightSample> samples,
  required Set<String> daysWithBodyweight,
}) {
  final newestFirst = [...samples]..sort((a, b) => b.at.compareTo(a.at));
  final result = <String, ({double kg, DateTime at})>{};
  for (final sample in newestFirst) {
    final kg = sample.kg;
    if (!kg.isFinite || kg < _minKg || kg > _maxKg) continue;
    final day = healthWeightDay(sample.at);
    if (daysWithBodyweight.contains(day)) continue;
    result.putIfAbsent(day, () => (kg: kg, at: sample.at.toLocal()));
  }
  return result;
}

/// The day a sample is filed under, in the format bodyweight entries use.
String healthWeightDay(DateTime at) =>
    DateFormat('yyyy-MM-dd').format(at.toLocal());
