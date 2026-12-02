/// Reads Hevy's "Export Workouts" CSV into plain workouts, exercises and sets.
///
/// One CSV row is one set. Rows sharing a title, start and end time are one
/// workout; consecutive rows with the same exercise title are one exercise
/// block. An exercise that comes back later in the same workout (after a
/// different one) is kept as a second block, so the original order survives.
///
/// Pure Dart: no Flutter, no Drift.
library;

import 'package:herculex/features/workout_import/domain/imported_workout.dart';

const _kgPerLb = 0.45359237;
const _metersPerKm = 1000.0;
const _metersPerMile = 1609.344;

/// Thrown when the file is not a Hevy workout export. [message] is shown to
/// the user as is.
class HevyCsvFormatException implements Exception {
  final String message;
  const HevyCsvFormatException(this.message);

  @override
  String toString() => message;
}

/// Parses a Hevy workout export. Throws [HevyCsvFormatException] when the
/// file is not one.
List<ImportedWorkout> parseHevyCsv(String text) {
  final rows = parseCsvRows(text);
  if (rows.isEmpty) {
    throw const HevyCsvFormatException('The file is empty.');
  }
  final header = [for (final cell in rows.first) cell.trim().toLowerCase()];
  final columns = _HevyColumns.from(header);

  final workouts = <String, _WorkoutBuilder>{};
  for (var i = 1; i < rows.length; i++) {
    final row = rows[i];
    if (row.every((cell) => cell.trim().isEmpty)) continue;
    final title = columns.text(row, 'title') ?? 'Workout';
    final startRaw = columns.text(row, 'start_time');
    final endRaw = columns.text(row, 'end_time');
    final exerciseTitle = columns.text(row, 'exercise_title');
    if (startRaw == null || exerciseTitle == null) continue;
    final startedAt = parseHevyDate(startRaw);
    if (startedAt == null) {
      throw HevyCsvFormatException(
        'Row ${i + 1} has a start time this app cannot read: "$startRaw".',
      );
    }
    final endedAt = endRaw == null ? null : parseHevyDate(endRaw);
    final key = '$title\u0000$startRaw\u0000${endRaw ?? ''}';
    final workout = workouts.putIfAbsent(
      key,
      () => _WorkoutBuilder(
        title: title,
        startedAt: startedAt,
        endedAt: endedAt != null && endedAt.isAfter(startedAt)
            ? endedAt
            : startedAt,
        description: columns.text(row, 'description'),
      ),
    );
    workout.add(
      exerciseTitle: exerciseTitle,
      supersetId: columns.text(row, 'superset_id'),
      notes: columns.text(row, 'exercise_notes'),
      set: columns.set(row),
    );
  }

  final result = [for (final builder in workouts.values) builder.build()]
    ..sort((a, b) => a.startedAt.compareTo(b.startedAt));
  return List.unmodifiable(result);
}

/// Splits RFC 4180 CSV text into rows of cells. Handles quoted cells with
/// commas, doubled quotes and line breaks, CRLF endings and a leading BOM.
List<List<String>> parseCsvRows(String text) {
  final rows = <List<String>>[];
  var row = <String>[];
  final cell = StringBuffer();
  var inQuotes = false;
  final start = text.startsWith('﻿') ? 1 : 0;

  void endCell() {
    row.add(cell.toString());
    cell.clear();
  }

  void endRow() {
    endCell();
    rows.add(row);
    row = <String>[];
  }

  for (var i = start; i < text.length; i++) {
    final char = text[i];
    if (inQuotes) {
      if (char == '"') {
        if (i + 1 < text.length && text[i + 1] == '"') {
          cell.write('"');
          i++;
        } else {
          inQuotes = false;
        }
      } else {
        cell.write(char);
      }
      continue;
    }
    switch (char) {
      case '"':
        inQuotes = true;
      case ',':
        endCell();
      case '\r':
        if (i + 1 < text.length && text[i + 1] == '\n') i++;
        endRow();
      case '\n':
        endRow();
      default:
        cell.write(char);
    }
  }
  if (cell.isNotEmpty || row.isNotEmpty) endRow();
  return rows;
}

const _months = {
  'jan': 1,
  'feb': 2,
  'mar': 3,
  'apr': 4,
  'may': 5,
  'jun': 6,
  'jul': 7,
  'aug': 8,
  'sep': 9,
  'oct': 10,
  'nov': 11,
  'dec': 12,
};

final _monthFirst = RegExp(
  r'^([A-Za-z]{3})[a-z]*\.?\s+(\d{1,2}),?\s+(\d{4}),?\s+(\d{1,2}):(\d{2})\s*([AaPp][Mm])?$',
);
final _dayFirst = RegExp(
  r'^(\d{1,2})\s+([A-Za-z]{3})[a-z]*\.?,?\s+(\d{4}),?\s+(\d{1,2}):(\d{2})\s*([AaPp][Mm])?$',
);

/// Reads Hevy's local wall-clock times: "Nov 2, 2026, 6:32 PM" (US export),
/// "2 Nov 2026, 18:32" (other locales) and ISO 8601. Returns a local
/// [DateTime], because Hevy writes the time the workout showed on the phone.
DateTime? parseHevyDate(String raw) {
  final value = raw.trim();
  final monthFirst = _monthFirst.firstMatch(value);
  if (monthFirst != null) {
    return _build(
      month: monthFirst.group(1)!,
      day: monthFirst.group(2)!,
      year: monthFirst.group(3)!,
      hour: monthFirst.group(4)!,
      minute: monthFirst.group(5)!,
      meridiem: monthFirst.group(6),
    );
  }
  final dayFirst = _dayFirst.firstMatch(value);
  if (dayFirst != null) {
    return _build(
      month: dayFirst.group(2)!,
      day: dayFirst.group(1)!,
      year: dayFirst.group(3)!,
      hour: dayFirst.group(4)!,
      minute: dayFirst.group(5)!,
      meridiem: dayFirst.group(6),
    );
  }
  return DateTime.tryParse(value)?.toLocal();
}

DateTime? _build({
  required String month,
  required String day,
  required String year,
  required String hour,
  required String minute,
  String? meridiem,
}) {
  final monthNumber = _months[month.toLowerCase()];
  if (monthNumber == null) return null;
  var h = int.parse(hour);
  final m = int.parse(minute);
  if (meridiem != null) {
    final pm = meridiem.toLowerCase() == 'pm';
    if (h < 1 || h > 12) return null;
    h = h % 12 + (pm ? 12 : 0);
  }
  if (h > 23 || m > 59) return null;
  return DateTime(int.parse(year), monthNumber, int.parse(day), h, m);
}

class _HevyColumns {
  final Map<String, int> _index;
  final double _weightFactor;
  final String? _weightColumn;
  final double _distanceFactor;
  final String? _distanceColumn;

  const _HevyColumns(
    this._index,
    this._weightColumn,
    this._weightFactor,
    this._distanceColumn,
    this._distanceFactor,
  );

  factory _HevyColumns.from(List<String> header) {
    final index = {for (var i = 0; i < header.length; i++) header[i]: i};
    const required = ['title', 'start_time', 'exercise_title', 'set_index'];
    final missing = [
      for (final column in required)
        if (!index.containsKey(column)) column,
    ];
    if (missing.isNotEmpty) {
      throw const HevyCsvFormatException(
        'This is not a Hevy workout export. In Hevy, use '
        'Settings → Export & Import Data → Export Workouts.',
      );
    }
    final (weightColumn, weightFactor) = index.containsKey('weight_kg')
        ? ('weight_kg', 1.0)
        : index.containsKey('weight_lbs')
        ? ('weight_lbs', _kgPerLb)
        : (null, 1.0);
    final (distanceColumn, distanceFactor) = index.containsKey('distance_km')
        ? ('distance_km', _metersPerKm)
        : index.containsKey('distance_miles')
        ? ('distance_miles', _metersPerMile)
        : (null, 1.0);
    return _HevyColumns(
      index,
      weightColumn,
      weightFactor,
      distanceColumn,
      distanceFactor,
    );
  }

  String? text(List<String> row, String column) {
    final i = _index[column];
    if (i == null || i >= row.length) return null;
    final value = row[i].trim();
    return value.isEmpty ? null : value;
  }

  double? _number(List<String> row, String? column) {
    if (column == null) return null;
    final raw = text(row, column);
    return raw == null ? null : double.tryParse(raw.replaceAll(',', '.'));
  }

  ImportedSet set(List<String> row) {
    final weight = _number(row, _weightColumn);
    final reps = _number(row, 'reps');
    final distance = _number(row, _distanceColumn);
    final duration = _number(row, 'duration_seconds');
    final rpe = _number(row, 'rpe');
    final type = (text(row, 'set_type') ?? 'normal').toLowerCase();
    return ImportedSet(
      weightKg: weight == null ? null : weight * _weightFactor,
      reps: reps?.round(),
      distanceM: distance == null || distance <= 0
          ? null
          : distance * _distanceFactor,
      durationSeconds: duration == null || duration <= 0
          ? null
          : duration.round(),
      rpe: rpe == null || rpe <= 0 ? null : rpe,
      isWarmup: type == 'warmup',
      isDropSet: type == 'dropset',
    );
  }
}

class _WorkoutBuilder {
  final String title;
  final DateTime startedAt;
  final DateTime endedAt;
  final String? description;
  final List<_ExerciseBuilder> _exercises = [];

  _WorkoutBuilder({
    required this.title,
    required this.startedAt,
    required this.endedAt,
    this.description,
  });

  void add({
    required String exerciseTitle,
    required String? supersetId,
    required String? notes,
    required ImportedSet set,
  }) {
    final last = _exercises.isEmpty ? null : _exercises.last;
    if (last != null && last.title == exerciseTitle) {
      last.sets.add(set);
      return;
    }
    _exercises.add(
      _ExerciseBuilder(exerciseTitle, supersetId, notes)..sets.add(set),
    );
  }

  ImportedWorkout build() => ImportedWorkout(
    title: title,
    startedAt: startedAt,
    endedAt: endedAt,
    description: description,
    exercises: List.unmodifiable([
      for (final exercise in _exercises)
        ImportedExercise(
          title: exercise.title,
          supersetId: exercise.supersetId,
          notes: exercise.notes,
          sets: List.unmodifiable(exercise.sets),
        ),
    ]),
  );
}

class _ExerciseBuilder {
  final String title;
  final String? supersetId;
  final String? notes;
  final List<ImportedSet> sets = [];

  _ExerciseBuilder(this.title, this.supersetId, this.notes);
}
