import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/workout_import/domain/health_workout.dart';
import 'package:herculex/features/workout_import/domain/imported_workout.dart';

HealthWorkout _workout(
  String id, {
  String activity = 'Running',
  DateTime? start,
  Duration length = const Duration(minutes: 40),
  int? kcal,
  int? distanceM,
  String appId = 'com.strava.stravaride',
  String appName = 'Strava',
  bool isWalk = false,
}) {
  final from = start ?? DateTime(2026, 12, 1, 7);
  return HealthWorkout(
    id: id,
    activity: activity,
    start: from,
    end: from.add(length),
    kcal: kcal,
    distanceM: distanceM,
    appId: appId,
    appName: appName,
    isWalk: isWalk,
  );
}

List<String> _ids(List<HealthWorkout> workouts) => [
  for (final w in workouts) w.id,
];

void main() {
  group('selectHealthWorkouts', () {
    test('leaves out what Herculex wrote to Health itself', () {
      final selected = selectHealthWorkouts([
        _workout('phone', appId: 'com.ams.herculex'),
        _workout(
          'watch',
          appId: 'com.ams.herculex.watchkitapp',
          start: DateTime(2026, 12, 2, 7),
        ),
        _workout('other', start: DateTime(2026, 12, 3, 7)),
      ]);

      expect(_ids(selected), ['other']);
    });

    test('leaves out entries with no length', () {
      expect(
        selectHealthWorkouts([_workout('empty', length: Duration.zero)]),
        isEmpty,
      );
    });

    test('two recordings of one run become the one with more data', () {
      final selected = selectHealthWorkouts([
        _workout('bare', length: const Duration(minutes: 45)),
        _workout(
          'full',
          start: DateTime(2026, 12, 1, 7, 1),
          kcal: 410,
          distanceM: 7200,
        ),
      ]);

      expect(_ids(selected), ['full']);
    });

    test('with the same data the longer recording wins', () {
      final selected = selectHealthWorkouts([
        _workout('short', length: const Duration(minutes: 30), kcal: 300),
        _workout('long', length: const Duration(minutes: 40), kcal: 380),
      ]);

      expect(_ids(selected), ['long']);
    });

    test('workouts that only touch or overlap a little are both kept', () {
      final selected = selectHealthWorkouts([
        _workout('second', start: DateTime(2026, 12, 1, 7, 35)),
        _workout('first'),
        _workout('third', start: DateTime(2026, 12, 1, 8, 15)),
      ]);

      expect(_ids(selected), ['first', 'second', 'third']);
    });
  });

  test('a suggestion is neither a walk nor under ten minutes', () {
    final suggested = suggestibleHealthWorkouts([
      _workout('walk', isWalk: true, activity: 'Walking'),
      _workout(
        'tiny',
        start: DateTime(2026, 12, 2, 7),
        length: const Duration(minutes: 9),
      ),
      _workout(
        'older',
        start: DateTime(2026, 11, 30, 7),
        length: const Duration(minutes: 10),
      ),
      _workout('newer', start: DateTime(2026, 12, 3, 7)),
    ]);

    expect(_ids(suggested), ['newer', 'older'], reason: 'newest first');
  });

  test('an imported entry is a summary without exercises', () {
    final imported = _workout('abc', kcal: 410, distanceM: 7234).toImported();

    expect(imported.title, 'Running');
    expect(imported.externalId, 'abc');
    expect(imported.caloriesKcal, 410);
    expect(imported.exercises, isEmpty);
    expect(imported.description, 'Recorded by Strava\nDistance: 7.23 km');
  });

  test('a health entry is known by its id, not by its times', () {
    final first = _workout('abc').toImported();
    final moved = _workout('abc', start: DateTime(2026, 12, 1, 8)).toImported();

    expect(
      first.sourceKey(ImportSource.appleHealth),
      moved.sourceKey(ImportSource.appleHealth),
    );
  });

  test('the notes of each health source are recognised', () {
    for (final source in [
      ImportSource.appleHealth,
      ImportSource.healthConnect,
    ]) {
      expect(source.isHealth, isTrue);
      expect(importSourceOf('${importedNotePrefix(source)}\nx'), source);
    }
    expect(ImportSource.hevy.isHealth, isFalse);
  });

  test('overlap is measured against the shorter workout', () {
    DateTime at(int minute) => DateTime(2026, 12, 1, 7, minute);

    expect(overlapShare(at(0), at(40), at(10), at(20)), 1.0);
    expect(overlapShare(at(0), at(20), at(10), at(50)), 0.5);
    expect(overlapShare(at(0), at(20), at(20), at(40)), 0.0);
    expect(overlapShare(at(0), at(0), at(0), at(40)), 0.0);
  });
}
