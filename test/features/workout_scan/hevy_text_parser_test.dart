import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/data/local/exercise_importer.dart';
import 'package:herculex/features/workout_import/data/workout_import_repository.dart';
import 'package:herculex/features/workout_import/domain/import_exercise_resolver.dart';
import 'package:herculex/features/workout_import/domain/imported_workout.dart';
import 'package:herculex/features/workout_scan/domain/hevy_text_parser.dart';
import 'package:herculex/features/workout_scan/domain/scanned_workout.dart';
import 'package:herculex/features/workouts/data/workouts_repository.dart';

import '../../support/fake_clock.dart';
import '../../support/test_database.dart';

/// The founder's own workout, copied from Hevy on 2026-12-23.
final _fixture = File(
  'test/fixtures/hevy_text/kettlebell_circuit.txt',
).readAsStringSync();

const _head = 'Title\nWednesday, Dec 23, 2026 at 21:11\n\n';

ScannedSet _oneSet(String line) =>
    parseHevyText('${_head}Bench Press\n$line')!.exercises.single.sets.single;

DateTime? _startOf(String line) =>
    parseHevyText('Title\n$line\n\nBench Press\nSet 1: 5 reps')!.startedAt;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the founder\'s workout', () {
    test('title, start, exercises and sets are all read', () {
      final w = parseHevyText(_fixture)!;
      expect(w.title, 'NIMAŠ ČASA | 8 MIN | Kettlebell Circuit');
      expect(w.startedAt, DateTime(2026, 12, 23, 21, 11));
      expect(w.exercises, hasLength(11));
      expect(w.setCount, 39);
      expect(w.exercises[0].sets.map((e) => e.reps), [5, 6, 5, 5]);
      expect(w.exercises[0].sets[0].weightKg, 16);
      expect(w.exercises[8].name, 'Push Up');
      expect(
        (w.exercises[8].sets[0].reps, w.exercises[8].sets[0].weightKg),
        (5, null),
      );
      // A repeated exercise stays a second block, in order.
      expect(
        [w.exercises[1].name, w.exercises[4].name],
        ['Kettlebell Swing', 'Kettlebell Swing'],
      );
      expect(w.exercises[10].sets.single.reps, 10);
    });

    test('Windows line endings and missing blank lines read the same', () {
      for (final text in [
        _fixture.replaceAll('\n', '\r\n'),
        _fixture.replaceAll('\n\n', '\n'),
      ]) {
        final w = parseHevyText(text)!;
        expect((w.exercises.length, w.setCount), (11, 39));
        expect(w.title, 'NIMAŠ ČASA | 8 MIN | Kettlebell Circuit');
      }
    });
  });

  // Assumed forms: only the fixture's shape is confirmed.
  group('other forms a set can take', () {
    test('decimal comma and RPE', () {
      expect(_oneSet('Set 1: 82,5 kg x 5 @ 8 rpe').weightKg, 82.5);
    });

    test('pounds become kilograms', () {
      expect(_oneSet('Set 1: 135 lb x 5').weightKg, closeTo(61.23, 0.01));
      expect(_oneSet('Set 1: 135 lbs x 5').weightKg, closeTo(61.23, 0.01));
    });

    test('a hold is a duration', () {
      expect(_oneSet('Set 1: 1min 30s').durationSeconds, 90);
      expect(_oneSet('Set 1: 45s').durationSeconds, 45);
    });

    test('a 12-hour start time', () {
      expect(
        _startOf('Friday, Dec 18, 2026 at 6:02pm'),
        DateTime(2026, 12, 18, 18, 2),
      );
      expect(
        _startOf('Friday, Dec 18, 2026 at 12:05 AM'),
        DateTime(2026, 12, 18, 0, 5),
      );
    });

    test('a number that could be a thousand is not guessed', () {
      expect(parseHevyText('${_head}Leg Press\nSet 1: 1,000 lb x 5'), isNull);
    });
  });

  group('text that is not read on the phone', () {
    test('is no workout', () {
      for (final t in [
        '',
        'see you at 6',
        'https://hevy.com/workout/abc',
        'Bench Press (Barbell)',
        'bench 3x5 at 80, then rows 3x10 50kg',
      ]) {
        expect(parseHevyText(t), isNull, reason: t);
      }
    });

    test('an unreadable set line rejects the parse, so no set disappears '
        'silently', () {
      expect(parseHevyText('$_fixture\nSet 2: ???'), isNull);
    });

    test('an exercise written another way rejects the parse', () {
      expect(parseHevyText('$_fixture\n\nTreadmill\n2.5 km in 15 min'), isNull);
    });

    test('a note between sets is not mistaken for an exercise', () {
      expect(
        parseHevyText(
          '${_head}Bench Press\nSet 1: 5 reps\nfelt heavy\nSet 2: 5 reps',
        ),
        isNull,
      );
    });
  });

  group('names, against the bundled catalog', () {
    late AppDatabase db;
    late ImportExerciseResolver resolver;
    late Map<int, String?> slugs;

    setUpAll(() async {
      db = await openTestDatabase();
      await ExerciseImporter.runFromJson(
        db,
        File('assets/data/exercises.json').readAsStringSync(),
      );
      final catalog = await WorkoutImportRepository(
        db,
        WorkoutsRepository(db, FakeClock(DateTime(2026, 12, 23))),
      ).catalog();
      resolver = ImportExerciseResolver(catalog);
      slugs = {for (final c in catalog) c.id: c.slug};
    });
    tearDownAll(() => db.close());

    ExerciseResolution resolve(String name) => resolver.resolve(
      ImportSource.text,
      name,
      const [ImportedSet(weightKg: 16, reps: 5)],
    );

    String? slugOf(String name) =>
        slugs[(resolve(name) as MatchedExercise).exerciseId];

    test('every exercise of the sample that the catalog has', () {
      expect(slugOf('Kettlebell Clean'), 'kettlebell-clean');
      expect(slugOf('Kettlebell Swing'), 'kettlebell-swing');
      expect(slugOf('Push Up'), 'standard-push-up');
      expect(slugOf('Thruster (Kettlebell)'), 'kettlebell-thruster');
      expect(slugOf('Kettlebell Goblet Squat'), 'goblet-squat');
      expect(slugOf('Pullover (Dumbbell)'), 'dumbbell-pullover');
      expect(
        slugOf('Triceps Extension (Dumbbell)'),
        'overhead-dumbbell-tricep',
      );
    });

    test('a movement the catalog does not have stays new', () {
      expect(resolve('supine press'), isA<NewCustomExercise>());
    });

    test('a misspelt kettlebell still finds the exercise', () {
      expect(slugOf('Kettlebel Upright Row'), 'kettlebell-upright-row');
    });
  });
}
