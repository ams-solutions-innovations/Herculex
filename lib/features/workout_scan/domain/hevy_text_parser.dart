/// Reads a workout shared as text from Hevy, on the phone: free, offline and
/// exact when the format is known.
///
/// ```
/// Title
/// Wednesday, Dec 23, 2026 at 21:11
///
/// Exercise name
/// Set 1: 16 kg x 5
/// ```
///
/// Only that shape is confirmed. Pounds, 12-hour times, decimals, RPE and
/// timed sets are assumed. The reading is all or nothing: one line that is not
/// understood hands the whole text to the AI, so nothing disappears silently.
///
/// Pure Dart: no Flutter, no Drift.
library;

import 'package:herculex/core/utils/units.dart' show Units;
import 'package:herculex/features/workout_scan/domain/scanned_workout.dart';

final _lineBreak = RegExp(r'\r\n?|\n');
final _link = RegExp(r'^(https?://|www\.)\S+$', caseSensitive: false);
const _signature = '@hevyapp';

final _setLine = RegExp(r'^set\s+(\d+)\s*:\s*(.*)$', caseSensitive: false);
final _rpe = RegExp(
  r'\s*@\s*(?:rpe\s*)?\d+(?:[.,]\d)?(?:\s*rpe)?$',
  caseSensitive: false,
);

/// Two decimals at most: "1,000" may be a thousand, and is not guessed.
final _weighted = RegExp(
  r'^(\d+(?:[.,]\d{1,2})?)\s*(kg|lbs?)\s*x\s*(\d+)$',
  caseSensitive: false,
);
final _repsOnly = RegExp(r'^(\d+)\s*reps?$', caseSensitive: false);
final _duration = RegExp(
  r'^(?:(\d+)\s*hr?)?\s*(?:(\d+)\s*min)?\s*(?:(\d+)\s*s(?:ec)?)?$',
  caseSensitive: false,
);

final _date = RegExp(
  r'^(?:[a-z]+,\s*)?([a-z]{3,9})\.?\s+(\d{1,2}),\s*(\d{4})\s+at\s+'
  r'(\d{1,2}):(\d{2})\s*([ap])?(?:\.?m\.?)?$',
  caseSensitive: false,
);
const _months = [
  'jan', 'feb', 'mar', 'apr', 'may', 'jun', //
  'jul', 'aug', 'sep', 'oct', 'nov', 'dec',
];

/// Null means "not this format, try the AI".
ScannedWorkout? parseHevyText(String text) {
  final lines = [
    for (final line in text.split(_lineBreak).map((l) => l.trim()))
      if (line.isNotEmpty &&
          !_link.hasMatch(line) &&
          line.toLowerCase() != _signature)
        line,
  ];

  final firstSet = lines.indexWhere(_setLine.hasMatch);
  // A set needs an exercise name above it.
  if (firstSet < 1) return null;
  final header = lines.sublist(0, firstSet - 1);
  if (header.length > 2) return null;

  final startedAt = header.isEmpty ? null : _startTime(header.last);
  // Two header lines are a title and a date; anything else is unknown.
  if (header.length == 2 && startedAt == null) return null;
  final title = header.length > (startedAt == null ? 0 : 1)
      ? header.first
      : null;

  final exercises = <ScannedExercise>[];
  var i = firstSet - 1;
  while (i < lines.length) {
    final name = lines[i++];
    final sets = <ScannedSet>[];
    while (i < lines.length) {
      final match = _setLine.firstMatch(lines[i]);
      if (match == null) break;
      // Numbering that does not run 1, 2, 3 means a line in between was
      // taken for an exercise.
      if (int.tryParse(match[1]!) != sets.length + 1) return null;
      final set = _set(match[2]!);
      if (set == null) return null;
      sets.add(set);
      i++;
    }
    if (sets.isEmpty) return null;
    exercises.add(ScannedExercise(name: name, sets: List.unmodifiable(sets)));
  }

  return ScannedWorkout(
    title: title,
    startedAt: startedAt,
    exercises: List.unmodifiable(exercises),
  );
}

ScannedSet? _set(String raw) {
  final value = raw.replaceFirst(_rpe, '').trim();

  final weighted = _weighted.firstMatch(value);
  if (weighted != null) {
    final weight = double.parse(weighted[1]!.replaceAll(',', '.'));
    final pounds = weighted[2]!.toLowerCase() != 'kg';
    final reps = int.tryParse(weighted[3]!);
    if (reps == null || reps == 0) return null;
    return ScannedSet(
      reps: reps,
      weightKg: pounds ? Units.lbToKg(weight) : weight,
    );
  }

  final repsOnly = _repsOnly.firstMatch(value);
  if (repsOnly != null) {
    final reps = int.tryParse(repsOnly[1]!);
    return reps == null || reps == 0 ? null : ScannedSet(reps: reps);
  }

  final duration = _duration.firstMatch(value);
  if (duration != null) {
    int part(int group) => int.tryParse(duration[group] ?? '') ?? 0;
    final seconds = part(1) * 3600 + part(2) * 60 + part(3);
    return seconds == 0 ? null : ScannedSet(durationSeconds: seconds);
  }
  return null;
}

DateTime? _startTime(String line) {
  final match = _date.firstMatch(line);
  if (match == null) return null;
  final month = _months.indexOf(match[1]!.substring(0, 3).toLowerCase()) + 1;
  final day = int.parse(match[2]!);
  final year = int.parse(match[3]!);
  var hour = int.parse(match[4]!);
  final minute = int.parse(match[5]!);
  final half = match[6]?.toLowerCase();
  if (half != null) {
    if (hour < 1 || hour > 12) return null;
    hour = hour % 12 + (half == 'p' ? 12 : 0);
  }
  if (month == 0 || hour > 23 || minute > 59) return null;
  final start = DateTime(year, month, day, hour, minute);
  // DateTime rolls Feb 30 over into March.
  return start.month == month && start.day == day ? start : null;
}
