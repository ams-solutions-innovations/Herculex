import 'package:herculex/core/utils/units.dart';
import 'package:herculex/features/analytics/domain/training_snapshot.dart';
import 'package:herculex/features/workouts/domain/exercise_progress.dart';
import 'package:herculex/features/workouts/domain/logging_metric.dart';
import 'package:herculex/features/workouts/domain/set_type.dart';
import 'package:intl/intl.dart';

/// A number with its unit apart, so the unit can be set smaller.
typedef ValueAndUnit = ({String value, String unit});

/// Turns the figures of [ExerciseProgress] into text, in the user's units.
class ExerciseProgressFormat {
  const ExerciseProgressFormat({
    required this.weight,
    required this.distance,
    required this.measure,
  });

  final WeightFormat weight;
  final DistanceFormat distance;
  final ExerciseMeasure measure;

  static final _thousands = NumberFormat('#,##0', 'en_US');

  /// `2 140`.
  static String grouped(num value) =>
      _thousands.format(value).replaceAll(',', ' ');

  static String shortDate(DateTime date) => DateFormat('MMM d').format(date);

  static String daysAgo(DateTime date, DateTime now) {
    final days = DateTime(
      now.year,
      now.month,
      now.day,
    ).difference(DateTime(date.year, date.month, date.day)).inDays;
    return switch (days) {
      <= 0 => 'today',
      1 => 'yesterday',
      _ => '$days days ago',
    };
  }

  static String clock(num seconds) {
    final total = seconds.round();
    final minutes = total ~/ 60;
    final rest = total % 60;
    if (minutes == 0) return '${rest}s';
    return rest == 0 ? '${minutes}m' : '${minutes}m ${rest}s';
  }

  /// A value of the measure, e.g. a best estimate or a longest hold.
  ValueAndUnit measured(double value) => switch (measure) {
    ExerciseMeasure.e1rm => (
      value: weight.formatValue(value, decimals: 0),
      unit: weight.suffix,
    ),
    ExerciseMeasure.reps => (value: '${value.round()}', unit: 'reps'),
    ExerciseMeasure.duration => (value: clock(value), unit: ''),
    ExerciseMeasure.distance => (
      value: distance.formatValue(value, decimals: 0),
      unit: distance.suffix,
    ),
    ExerciseMeasure.calories => (value: '${value.round()}', unit: 'kcal'),
  };

  String measuredText(double value) {
    final parts = measured(value);
    return parts.unit.isEmpty ? parts.value : '${parts.value} ${parts.unit}';
  }

  /// A session total: tonnage for load-scored work, else the summed measure.
  String total(double value) => measure == ExerciseMeasure.e1rm
      ? '${grouped(weight.toDisplay(value))} ${weight.suffix}'
      : measuredText(value);

  /// The figure for everything ever done, short enough for a small tile.
  ValueAndUnit grandTotal(double value) {
    if (measure != ExerciseMeasure.e1rm) return measured(value);
    final shown = weight.toDisplay(value);
    if (shown < 10000) return (value: grouped(shown), unit: weight.suffix);
    final thousands = (shown / 1000).toStringAsFixed(1);
    return (value: thousands, unit: weight.isMetric ? 't' : 'k lb');
  }

  /// `100 × 6`, without the weight unit.
  String loadTimesReps(ResolvedSet set) =>
      '${weight.formatValue(shownLoadKg(set))} × ${set.set.reps}';

  /// `100 kg × 6`, or whatever the exercise is logged as.
  String set(ResolvedSet set) {
    final metric = set.metric;
    final load = shownLoadKg(set);
    final parts = <String>[
      if (metric.has(SetField.weight) && load > 0) weight.format(load),
      if (metric.has(SetField.reps)) '${set.countedReps}',
      if (metric.has(SetField.duration) && set.set.durationSeconds != null)
        clock(set.set.durationSeconds!),
      if (metric.has(SetField.distance) && set.set.distanceM != null)
        distance.format(set.set.distanceM!),
      if (metric.has(SetField.calories) && set.set.calories != null)
        '${set.set.calories} kcal',
    ];
    if (parts.isEmpty) return 'Completed';
    if (parts.length == 1 && metric.has(SetField.reps)) {
      return '${parts.single} reps';
    }
    return parts.join(' × ');
  }

  /// What was special about a set, e.g. `Drop set · Belt`.
  static String? setNote(ResolvedSet set) {
    final parts = [
      if (set.setType != SetType.standard && !set.set.isWarmup)
        set.setType.label,
      ...set.accessoryNames,
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  String sessionMeta(ExerciseSessionEntry entry) {
    final sets =
        '${entry.workingSets} ${entry.workingSets == 1 ? 'set' : 'sets'}';
    return [
      sets,
      if (entry.total > 0) total(entry.total),
      if (measure == ExerciseMeasure.e1rm && entry.best != null)
        'e1RM ${weight.formatValue(entry.best!, decimals: 0)}',
    ].join(' · ');
  }

  String _signed(double value, String Function(double) text) =>
      '${value < 0 ? '−' : '+'}${text(value.abs())}';

  /// The chip on a session card: `▲ 2.5 kg`, `▼ 1 rep` or `same`.
  String changeChip(TopSetChange change) {
    if (change.direction == 0) return 'same';
    final arrow = change.direction > 0 ? '▲' : '▼';
    return '$arrow ${_changeAmount(change)}';
  }

  String _changeAmount(TopSetChange change) {
    if (change.weightKg != 0) return weight.format(change.weightKg.abs());
    if (change.reps != 0) {
      final reps = change.reps.abs();
      return '$reps ${reps == 1 ? 'rep' : 'reps'}';
    }
    return measuredText(change.measure.abs());
  }

  /// `vs Nov 20: +2.5 kg top set · +180 kg volume`.
  String comparison(ExerciseSessionEntry entry) {
    final previous = entry.previous;
    final change = entry.change;
    if (entry.isHeaviestEver) return 'Heaviest weight ever on this lift';
    if (previous == null || change == null) return 'First logged session';
    final top = change.direction == 0
        ? 'same top set'
        : '${change.direction > 0 ? '+' : '−'}${_changeAmount(change)} top set';
    final difference = entry.total - previous.total;
    final totalName = measure == ExerciseMeasure.e1rm ? 'volume' : 'total';
    final totals = difference.abs() < 0.5
        ? null
        : '${_signed(difference, total)} $totalName';
    return ['vs ${shortDate(previous.date)}: $top', ?totals].join(' · ');
  }
}
