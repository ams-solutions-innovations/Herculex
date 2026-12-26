/// A workout as Apple Health or Health Connect reports it, and the rules for
/// which of them are worth bringing into Herculex.
///
/// Pure Dart: no Flutter, no Drift, no health plugin.
library;

import 'dart:math' as math;

import 'package:herculex/features/workout_import/domain/imported_workout.dart';

/// Bundle id (iOS) and package name (Android) of Herculex and its watch app.
const _ownAppPrefix = 'com.ams.herculex';

/// Shorter than this is a workout started by mistake and is not offered on the
/// Home card. A four-minute round is a real workout.
const healthSuggestionMinLength = Duration(minutes: 1);

class HealthWorkout {
  /// The health store's own id for the record.
  final String id;

  /// What the user did, e.g. "Running".
  final String activity;
  final DateTime start;
  final DateTime end;
  final int? kcal;
  final int? distanceM;

  /// Bundle id or package name of the app that recorded it.
  final String appId;
  final String appName;
  final bool isWalk;

  const HealthWorkout({
    required this.id,
    required this.activity,
    required this.start,
    required this.end,
    required this.appId,
    required this.appName,
    this.kcal,
    this.distanceM,
    this.isWalk = false,
  });

  Duration get length => end.difference(start);

  /// A summary to import: health stores hold no sets.
  ImportedWorkout toImported() {
    final lines = [
      if (appName.isNotEmpty) 'Recorded by $appName',
      if (distanceM case final metres? when metres > 0)
        'Distance: ${(metres / 1000).toStringAsFixed(2)} km',
    ];
    return ImportedWorkout(
      title: activity,
      startedAt: start,
      endedAt: end,
      description: lines.isEmpty ? null : lines.join('\n'),
      exercises: const [],
      externalId: id,
      caloriesKcal: kcal,
    );
  }
}

/// How much of the shorter of two time spans the other one covers, 0 to 1.
double overlapShare(
  DateTime aStart,
  DateTime aEnd,
  DateTime bStart,
  DateTime bEnd,
) {
  final from = aStart.isAfter(bStart) ? aStart : bStart;
  final to = aEnd.isBefore(bEnd) ? aEnd : bEnd;
  final shared = to.difference(from).inSeconds;
  final shorter = math.min(
    aEnd.difference(aStart).inSeconds,
    bEnd.difference(bStart).inSeconds,
  );
  if (shared <= 0 || shorter <= 0) return 0;
  return shared / shorter;
}

/// The real workouts in [read], in the order they happened: nothing Herculex
/// wrote itself, and one entry where two apps recorded the same workout.
List<HealthWorkout> selectHealthWorkouts(List<HealthWorkout> read) {
  final candidates = [
    for (final w in read)
      if (!w.appId.startsWith(_ownAppPrefix) && w.length > Duration.zero) w,
  ]..sort(_bestFirst);
  final kept = <HealthWorkout>[];
  for (final candidate in candidates) {
    final recordedAlready = kept.any(
      (other) =>
          overlapShare(
            candidate.start,
            candidate.end,
            other.start,
            other.end,
          ) >=
          0.5,
    );
    if (!recordedAlready) kept.add(candidate);
  }
  kept.sort((a, b) => a.start.compareTo(b.start));
  return List.unmodifiable(kept);
}

/// Of [workouts], those the Home card may offer, newest first.
List<HealthWorkout> suggestibleHealthWorkouts(List<HealthWorkout> workouts) {
  final suggestible = [
    for (final w in workouts)
      if (!w.isWalk && w.length >= healthSuggestionMinLength) w,
  ]..sort((a, b) => b.start.compareTo(a.start));
  return List.unmodifiable(suggestible);
}

int _bestFirst(HealthWorkout a, HealthWorkout b) {
  int data(HealthWorkout w) =>
      (w.kcal == null ? 0 : 1) + (w.distanceM == null ? 0 : 1);
  final byData = data(b).compareTo(data(a));
  if (byData != 0) return byData;
  final byLength = b.length.compareTo(a.length);
  return byLength != 0 ? byLength : a.id.compareTo(b.id);
}
