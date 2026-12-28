/// Heart rate of one workout as the watch recorded it. It stays on this device:
/// never a synced column, never logged.
class WorkoutHeartSummary {
  const WorkoutHeartSummary({
    required this.average,
    required this.highest,
    this.samples = const [],
  });

  final int average;
  final int highest;

  /// Seconds from the start of the workout and beats per minute.
  final List<({int second, int bpm})> samples;

  /// The watch's `{average, highest, samples: [[second, bpm]]}`, or null when
  /// there was no reading worth showing.
  static WorkoutHeartSummary? fromJson(Map<String, dynamic>? json) {
    final average = (json?['average'] as num?)?.round() ?? 0;
    final highest = (json?['highest'] as num?)?.round() ?? 0;
    if (average <= 0 || highest <= 0) return null;
    final raw = json!['samples'];
    return WorkoutHeartSummary(
      average: average,
      highest: highest,
      samples: [
        if (raw is List)
          for (final row in raw)
            if (row is List &&
                row.length == 2 &&
                row[0] is num &&
                row[1] is num &&
                (row[1] as num) > 0)
              (second: (row[0] as num).round(), bpm: (row[1] as num).round()),
      ],
    );
  }
}
