import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/workout_import/domain/imported_workout.dart';
import 'package:herculex/features/workout_scan/domain/scan_window.dart';
import 'package:herculex/features/workout_scan/domain/scanned_workout.dart';

Map<String, dynamic> _reading({String? unit = 'kg'}) => {
  'title': 'Push day',
  'weightUnit': unit,
  'photosAnalyzed': 2,
  'exercises': [
    {
      'name': 'Bench Press (Barbell)',
      'notes': 'pause',
      'sets': [
        {'reps': 8, 'weight': 60, 'durationSeconds': null},
        {'reps': 6, 'weight': 62.5, 'durationSeconds': null},
      ],
    },
    {
      'name': 'Plank',
      'sets': [
        {'reps': null, 'weight': null, 'durationSeconds': 45},
      ],
    },
  ],
};

void main() {
  group('reading the AI result', () {
    test('keeps title, exercises, sets and how many photos were read', () {
      final w = ScannedWorkout.fromResult(_reading());
      expect(w.title, 'Push day');
      expect(w.photosAnalyzed, 2);
      expect(w.exercises.map((e) => e.name), [
        'Bench Press (Barbell)',
        'Plank',
      ]);
      expect(w.exercises.first.notes, 'pause');
      expect(w.exercises.first.sets.map((s) => s.reps), [8, 6]);
      expect(w.exercises.first.sets.map((s) => s.weightKg), [60, 62.5]);
      expect(w.exercises.last.sets.single.durationSeconds, 45);
    });

    test('pounds are converted to kilograms once, here', () {
      final w = ScannedWorkout.fromResult(_reading(unit: 'lb'));
      expect(w.exercises.first.sets.first.weightKg, closeTo(27.2155, 0.001));
    });

    test('a missing unit is read as kilograms', () {
      final w = ScannedWorkout.fromResult(_reading(unit: null));
      expect(w.exercises.first.sets.first.weightKg, 60);
    });

    test('a result with no exercises is empty, not an error', () {
      expect(ScannedWorkout.fromResult({}).isEmpty, isTrue);
      expect(ScannedWorkout.fromResult({'exercises': 'x'}).isEmpty, isTrue);
    });

    test('rows that are not usable are skipped instead of crashing', () {
      final w = ScannedWorkout.fromResult({
        'exercises': [
          null,
          'text',
          {'name': ''},
          {
            'name': 'Row',
            'sets': [
              'junk',
              {'reps': '8'},
              {'reps': 10, 'weight': -4},
            ],
          },
        ],
      });
      expect(w.exercises.map((e) => e.name), ['Row']);
      expect(w.exercises.single.sets.map((s) => s.reps), [null, 10]);
      expect(w.exercises.single.sets.last.weightKg, isNull);
    });

    test('a blank title is no title', () {
      expect(ScannedWorkout.fromResult({'title': '  '}).title, isNull);
    });
  });

  group('editing the draft', () {
    test('removing an exercise leaves the others and the original intact', () {
      final w = ScannedWorkout.fromResult(_reading());
      final trimmed = w.withoutExercise(0);
      expect(trimmed.exercises.map((e) => e.name), ['Plank']);
      expect(w.exercises, hasLength(2));
    });

    test('an exercise can be replaced with an edited copy', () {
      final w = ScannedWorkout.fromResult(_reading());
      final edited = w.withExercise(
        1,
        w.exercises[1].copyWith(name: 'Forearm Plank'),
      );
      expect(edited.exercises[1].name, 'Forearm Plank');
      expect(w.exercises[1].name, 'Plank');
    });

    test('a set count and totals describe the draft', () {
      final w = ScannedWorkout.fromResult(_reading());
      expect(w.setCount, 3);
    });

    test('a set reads as a short line', () {
      expect(const ScannedSet(reps: 8, weightKg: 60).hasValues, isTrue);
      expect(const ScannedSet().hasValues, isFalse);
      expect(const ScannedSet(durationSeconds: 30).hasValues, isTrue);
    });
  });

  group('turning the draft into a workout to log', () {
    final end = DateTime(2026, 12, 20, 18);

    test('keeps order, sets and the title, ending when asked', () {
      final w = ScannedWorkout.fromResult(_reading());
      final imported = w.toImportedWorkout(endedAt: end, title: 'Push day');
      expect(imported.title, 'Push day');
      expect(imported.endedAt, end);
      expect(imported.exercises.map((e) => e.title), [
        'Bench Press (Barbell)',
        'Plank',
      ]);
      expect(imported.exercises.first.sets.map((s) => s.reps), [8, 6]);
      expect(imported.exercises.first.notes, 'pause');
      expect(imported.exercises.last.sets.single.durationSeconds, 45);
    });

    test('starts earlier by an estimate of the time the sets take', () {
      final w = ScannedWorkout.fromResult(_reading());
      final imported = w.toImportedWorkout(endedAt: end, title: 'x');
      expect(imported.startedAt.isBefore(end), isTrue);
      final minutes = end.difference(imported.startedAt).inMinutes;
      expect(minutes, inInclusiveRange(15, 120));
    });

    test('a window gives exact times and calories, no estimate', () {
      final window = ScanWindow(
        startedAt: DateTime(2026, 12, 20, 16),
        endedAt: DateTime(2026, 12, 20, 17, 5),
        caloriesKcal: 412,
      );
      final w = ScannedWorkout.fromResult(
        _reading(),
      ).toImportedWorkout(endedAt: end, title: 'Push', window: window);
      expect(
        (w.startedAt, w.endedAt, w.caloriesKcal),
        (window.startedAt, window.endedAt, 412),
      );
    });

    test('without a window ten sets are estimated at 25 minutes', () {
      const draft = ScannedWorkout(
        exercises: [
          ScannedExercise(
            name: 'Row',
            sets: [
              ScannedSet(reps: 1),
              ScannedSet(reps: 1),
              ScannedSet(reps: 1),
              ScannedSet(reps: 1),
              ScannedSet(reps: 1),
              ScannedSet(reps: 1),
              ScannedSet(reps: 1),
              ScannedSet(reps: 1),
              ScannedSet(reps: 1),
              ScannedSet(reps: 1),
            ],
          ),
        ],
      );
      final w = draft.toImportedWorkout(endedAt: end, title: 'x');
      expect(end.difference(w.startedAt), const Duration(minutes: 25));
      expect(w.caloriesKcal, isNull);
    });

    test('a long routine is capped at two hours', () {
      final w = ScannedWorkout.fromResult({
        'exercises': [
          for (var i = 0; i < 20; i++)
            {
              'name': 'Move $i',
              'sets': [
                for (var s = 0; s < 10; s++) {'reps': 10},
              ],
            },
        ],
      });
      final imported = w.toImportedWorkout(endedAt: end, title: 'x');
      expect(end.difference(imported.startedAt), const Duration(hours: 2));
    });

    test(
      'sets with nothing in them are not logged, nor their empty exercise',
      () {
        final w = ScannedWorkout.fromResult({
          'exercises': [
            {
              'name': 'Curl',
              'sets': [
                {'reps': 10, 'weight': 15},
                <String, dynamic>{},
              ],
            },
            {
              'name': 'Ghost',
              'sets': [<String, dynamic>{}],
            },
          ],
        });
        final imported = w.toImportedWorkout(endedAt: end, title: 'x');
        expect(imported.exercises.map((e) => e.title), ['Curl']);
        expect(imported.exercises.single.sets, hasLength(1));
      },
    );

    test('a workout with no usable set has nothing to log', () {
      final w = ScannedWorkout.fromResult({
        'exercises': [
          {
            'name': 'Ghost',
            'sets': [<String, dynamic>{}],
          },
        ],
      });
      expect(w.hasLoggableSets, isFalse);
      expect(ScannedWorkout.fromResult(_reading()).hasLoggableSets, isTrue);
    });
  });

  group('the photo import source', () {
    test('is not a health store and survives its id', () {
      expect(ImportSource.photo.isHealth, isFalse);
      expect(ImportSource.fromId('workout_photo'), ImportSource.photo);
      expect(importedNotePrefix(ImportSource.photo), 'Imported from Photos');
    });
  });
}
