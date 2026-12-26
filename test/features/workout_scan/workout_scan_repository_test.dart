import 'dart:io';

import 'package:drift/drift.dart' hide isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/data/local/exercise_importer.dart';
import 'package:herculex/features/workout_import/data/workout_import_repository.dart';
import 'package:herculex/features/workout_import/domain/imported_workout.dart';
import 'package:herculex/features/workout_scan/data/workout_scan_repository.dart';
import 'package:herculex/features/workout_scan/domain/hevy_text_parser.dart';
import 'package:herculex/features/workout_scan/domain/scan_window.dart';
import 'package:herculex/features/workout_scan/domain/scanned_workout.dart';
import 'package:herculex/features/workouts/data/templates_repository.dart';
import 'package:herculex/features/workouts/data/workouts_repository.dart';

import '../../support/fake_clock.dart';
import '../../support/test_database.dart';

ScannedWorkout _draft() => const ScannedWorkout(
  title: 'Push day',
  photosAnalyzed: 2,
  exercises: [
    ScannedExercise(
      name: 'Barbell Bench Press',
      notes: 'pause on the chest',
      sets: [
        ScannedSet(reps: 8, weightKg: 60),
        ScannedSet(reps: 6, weightKg: 62.5),
        ScannedSet(reps: 5, weightKg: 65),
      ],
    ),
    ScannedExercise(
      name: 'Zottman Curl Machine',
      sets: [ScannedSet(reps: 12, weightKg: 20)],
    ),
    ScannedExercise(
      name: 'Plank',
      sets: [ScannedSet(durationSeconds: 45), ScannedSet(durationSeconds: 45)],
    ),
  ],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late WorkoutScanRepository repo;

  setUp(() async {
    db = await openTestDatabase();
    await ExerciseImporter.runFromJson(
      db,
      File('assets/data/exercises.json').readAsStringSync(),
    );
    final workouts = WorkoutsRepository(db, FakeClock(DateTime(2026, 12, 20)));
    repo = WorkoutScanRepository(
      db,
      TemplatesRepository(db),
      WorkoutImportRepository(db, workouts),
    );
  });

  tearDown(() => db.close());

  Future<List<ExerciseCatalogData>> catalogNamed(String name) =>
      (db.select(db.exerciseCatalog)..where((e) => e.name.equals(name))).get();

  group('matching names for the review', () {
    test('a pasted workout matches the exercises its template uses', () async {
      // The Hevy import made these before the catalog had kettlebells.
      final workouts = WorkoutsRepository(db, FakeClock(DateTime(2026, 12, 2)));
      const own = [
        'Thruster (Kettlebell)',
        'Kettlebell Goblet Squat',
        'Kettlebell Curl',
        'Triceps Extension (Dumbbell)',
        'Pullover (Dumbbell)',
        'Kettlebell Around the World',
      ];
      for (final name in own) {
        await workouts.createCustomExercise(
          name: name,
          primaryMuscles: const ['Core'],
          equipment: 'Other',
          modality: 'other',
          loggingMetric: 'weight_reps',
          category: 'strength',
        );
      }
      final pasted = parseHevyText(
        File(
          'test/fixtures/hevy_text/kettlebell_circuit.txt',
        ).readAsStringSync(),
      )!;

      final matches = await repo.match(
        pasted.exercises,
        source: ImportSource.text,
      );

      expect(matches.where((m) => m.isNew), isEmpty);
      final names = {for (final m in matches) m.existingName};
      expect(names, containsAll(own));
      expect(names, isNot(contains('Kettlebell Thruster')));
    });

    test(
      'a catalog name is matched and a new one is flagged, writing nothing',
      () async {
        final before = await db.select(db.exerciseCatalog).get();

        final matches = await repo.match(_draft().exercises);

        expect(matches, hasLength(3));
        expect(matches[0].existingName, 'Barbell Bench Press');
        expect(matches[0].isNew, isFalse);
        expect(matches[1].isNew, isTrue);
        expect(matches[1].existingName, isNull);
        expect(matches[2].existingName, 'Plank');
        expect(
          (await db.select(db.exerciseCatalog).get()).length,
          before.length,
        );
      },
    );

    test('matching ignores case and punctuation, never guesses', () async {
      final matches = await repo.match(const [
        ScannedExercise(name: 'barbell bench press'),
        ScannedExercise(name: 'Bench'),
      ]);
      expect(matches[0].existingName, 'Barbell Bench Press');
      expect(matches[1].isNew, isTrue);
    });
  });

  group('Save as template', () {
    test(
      'creates the template with one set per scanned set and the numbers',
      () async {
        final saved = await repo.saveAsTemplate(_draft(), name: 'Push day');

        expect(saved.template.name, 'Push day');
        final exercises =
            await (db.select(db.templateExercises)
                  ..where((t) => t.templateId.equals(saved.template.id))
                  ..orderBy([(t) => OrderingTerm(expression: t.orderIndex)]))
                .get();
        expect(exercises, hasLength(3));
        final bench = (await catalogNamed('Barbell Bench Press')).single;
        expect(exercises[0].exerciseId, bench.id);
        expect(exercises[0].targetSets, 3);
        expect(exercises[0].targetRepsMin, 5);
        expect(exercises[0].targetRepsMax, 8);

        final sets =
            await (db.select(db.templateSets)
                  ..where((t) => t.templateExerciseId.equals(exercises[0].id))
                  ..orderBy([(t) => OrderingTerm(expression: t.setOrder)]))
                .get();
        expect(sets.map((s) => s.targetReps), [8, 6, 5]);
        expect(sets.map((s) => s.targetWeightKg), [60, 62.5, 65]);
      },
    );

    test(
      'an unknown exercise becomes a custom one, once, and is reported',
      () async {
        final saved = await repo.saveAsTemplate(_draft(), name: 'Push day');
        expect(saved.createdExercises, ['Zottman Curl Machine']);
        final created = await catalogNamed('Zottman Curl Machine');
        expect(created, hasLength(1));

        await repo.saveAsTemplate(_draft(), name: 'Push day again');
        expect(await catalogNamed('Zottman Curl Machine'), hasLength(1));
      },
    );

    test(
      'notes and timed sets are kept in the template notes, not dropped',
      () async {
        final saved = await repo.saveAsTemplate(_draft(), name: 'Push day');
        final notes = saved.template.notes ?? '';
        expect(notes, contains('Barbell Bench Press: pause on the chest'));
        expect(notes, contains('Plank: 2 × 45 s'));
      },
    );

    test('an exercise with no sets still gets a default three', () async {
      final saved = await repo.saveAsTemplate(
        const ScannedWorkout(exercises: [ScannedExercise(name: 'Plank')]),
        name: 'Core',
      );
      final exercises = await (db.select(
        db.templateExercises,
      )..where((t) => t.templateId.equals(saved.template.id))).get();
      expect(exercises.single.targetSets, 3);
    });

    test('nothing is written when the draft has no exercise', () async {
      await expectLater(
        repo.saveAsTemplate(const ScannedWorkout(), name: 'Empty'),
        throwsArgumentError,
      );
      expect(await db.select(db.workoutTemplates).get(), isEmpty);
    });
  });

  group('Log as workout', () {
    final end = DateTime(2026, 12, 20, 18);

    test(
      'writes one finished session with its sets, marked as from Photos',
      () async {
        final outcome = await repo.logAsWorkout(
          _draft(),
          endedAt: end,
          title: 'Push day',
        );

        expect(outcome.workouts, 1);
        final session = (await db.select(db.workoutSessions).get()).single;
        expect(session.name, 'Push day');
        expect(session.endedAt, end);
        expect(importSourceOf(session.notes), ImportSource.photo);
        final sets = await db.select(db.setEntries).get();
        // 3 bench + 1 curl + 2 timed planks.
        expect(sets, hasLength(6));
        expect(sets.every((s) => s.isCompleted), isTrue);
        expect(outcome.createdExercises, ['Zottman Curl Machine']);
      },
    );

    test('a text workout is marked as imported from text, with the known '
        'times', () async {
      final window = ScanWindow(
        startedAt: end.subtract(const Duration(minutes: 8)),
        endedAt: end,
        caloriesKcal: 90,
      );
      await repo.logAsWorkout(
        _draft(),
        endedAt: end,
        title: 'Push day',
        source: ImportSource.text,
        window: window,
      );
      final session = await db.select(db.workoutSessions).getSingle();
      expect(importSourceOf(session.notes), ImportSource.text);
      expect(session.startedAt, window.startedAt);
      expect(session.caloriesBurned, 90);
    });

    test('the same draft at the same time twice is not doubled', () async {
      await repo.logAsWorkout(_draft(), endedAt: end, title: 'Push day');
      final again = await repo.logAsWorkout(
        _draft(),
        endedAt: end,
        title: 'Push day',
      );
      expect(again.workouts, 0);
      expect(await db.select(db.workoutSessions).get(), hasLength(1));
    });

    test('a workout that overlaps one logged in Herculex is skipped', () async {
      await db
          .into(db.workoutSessions)
          .insert(
            WorkoutSessionsCompanion.insert(
              name: const Value('Real session'),
              startedAt: end.subtract(const Duration(minutes: 40)),
              endedAt: Value(end.add(const Duration(minutes: 20))),
            ),
          );
      final outcome = await repo.logAsWorkout(
        _draft(),
        endedAt: end,
        title: 'Push day',
      );
      expect(outcome.workouts, 0);
      expect(outcome.skipped, 1);
      expect(await db.select(db.workoutSessions).get(), hasLength(1));
    });

    test('a draft with nothing loggable writes nothing', () async {
      await expectLater(
        repo.logAsWorkout(
          const ScannedWorkout(
            exercises: [
              ScannedExercise(name: 'Plank', sets: [ScannedSet()]),
            ],
          ),
          endedAt: end,
          title: 'x',
        ),
        throwsArgumentError,
      );
      expect(await db.select(db.workoutSessions).get(), isEmpty);
    });

    test('undo removes the session through the import log ids', () async {
      final outcome = await repo.logAsWorkout(
        _draft(),
        endedAt: end,
        title: 'Push day',
      );
      final removed = await repo.undo(outcome.sessionUuids);
      expect(removed, 1);
      expect(
        (await db.select(db.workoutSessions).get()).where(
          (s) => s.deletedAt == null,
        ),
        isEmpty,
      );
    });
  });
}
