import 'dart:io';

import 'package:drift/drift.dart' hide isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/data/local/exercise_importer.dart';
import 'package:herculex/features/workout_import/data/workout_import_repository.dart';
import 'package:herculex/features/workout_import/domain/health_workout.dart';
import 'package:herculex/features/workout_import/domain/hevy_csv.dart';
import 'package:herculex/features/workout_import/domain/imported_workout.dart';
import 'package:herculex/features/workout_import/domain/replace_review.dart';
import 'package:herculex/features/workouts/data/workouts_repository.dart';

import '../../support/fake_clock.dart';
import '../../support/test_database.dart';

const _csv = '''
"title","start_time","end_time","description","exercise_title","superset_id","exercise_notes","set_index","set_type","weight_kg","reps","distance_km","duration_seconds","rpe"
"Push","Nov 2, 2026, 6:32 PM","Nov 2, 2026, 7:24 PM","","Bench Press (Barbell)",,"",0,"warmup",20,8,,,
"Push","Nov 2, 2026, 6:32 PM","Nov 2, 2026, 7:24 PM","","Bench Press (Barbell)",,"",1,"normal",80,5,,,
"Push","Nov 2, 2026, 6:32 PM","Nov 2, 2026, 7:24 PM","","Pull Up (Band)",0,"",0,"normal",25,8,,,
"Push","Nov 2, 2026, 6:32 PM","Nov 2, 2026, 7:24 PM","","supine press",0,"slow",0,"normal",30,10,,,
"Legs","Jan 14, 2025, 6:00 AM","Jan 14, 2025, 7:38 AM","First time","Squat (Barbell)",,"",0,"normal",100,5,,,
''';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late WorkoutImportRepository repo;
  late List<ImportedWorkout> workouts;

  setUp(() async {
    db = await openTestDatabase();
    await ExerciseImporter.runFromJson(
      db,
      File('assets/data/exercises.json').readAsStringSync(),
    );
    final clock = FakeClock(DateTime(2026, 12, 2, 12));
    repo = WorkoutImportRepository(db, WorkoutsRepository(db, clock));
    workouts = parseHevyCsv(_csv);
  });

  tearDown(() => db.close());

  Future<int> exerciseIdForSlug(String slug) async => (await (db.select(
    db.exerciseCatalog,
  )..where((e) => e.slug.equals(slug))).getSingle()).id;

  test('imports finished sessions whose sets count like logged ones', () async {
    final outcome = await repo.importWorkouts(ImportSource.hevy, workouts);

    expect(outcome.workouts, 2);
    expect(outcome.sets, 5);
    expect(outcome.createdExercises, ['supine press']);

    final sessions = await (db.select(
      db.workoutSessions,
    )..orderBy([(s) => OrderingTerm(expression: s.startedAt)])).get();
    expect(sessions.map((s) => s.name), ['Legs', 'Push']);
    expect(sessions.first.endedAt, DateTime(2025, 1, 14, 7, 38));
    expect(importSourceOf(sessions.first.notes), ImportSource.hevy);
    expect(sessions.first.notes, contains('First time'));
    expect(sessions.last.notes, contains('supine press: slow'));

    final sets = await db.select(db.setEntries).get();
    expect(sets.every((s) => s.isCompleted), isTrue);
    expect(sets.where((s) => s.isWarmup), hasLength(1));

    final benchId = await exerciseIdForSlug('barbell-bench-press');
    final bench = await (db.select(
      db.workoutExercises,
    )..where((e) => e.exerciseId.equals(benchId))).getSingle();
    expect(bench.orderIndex, 0);
  });

  test('band assistance is imported as reps only, never as load', () async {
    await repo.importWorkouts(ImportSource.hevy, workouts);
    final bandId = await exerciseIdForSlug('band-assisted-pull-up-wide-grip');
    final row = await (db.select(
      db.workoutExercises,
    )..where((e) => e.exerciseId.equals(bandId))).getSingle();
    final set = await (db.select(
      db.setEntries,
    )..where((s) => s.workoutExerciseId.equals(row.id))).getSingle();
    expect(set.weightKg, 0);
    expect(set.reps, 8);
    expect(row.supersetGroup, 1, reason: 'Hevy superset 0 → group 1');
  });

  test('a second import of the same file adds nothing', () async {
    await repo.importWorkouts(ImportSource.hevy, workouts);
    final preview = await repo.preview(ImportSource.hevy, workouts);
    expect(preview.newWorkouts, 0);
    expect(preview.alreadyImported, 2);

    final again = await repo.importWorkouts(ImportSource.hevy, workouts);
    expect(again.workouts, 0);
    expect(await db.select(db.workoutSessions).get(), hasLength(2));
    expect(
      (await db.select(db.exerciseCatalog).get()).where(
        (e) => e.name == 'supine press',
      ),
      hasLength(1),
      reason: 'the custom exercise from the first import is reused',
    );
  });

  test('skips a workout that overlaps one logged in Herculex', () async {
    await db
        .into(db.workoutSessions)
        .insert(
          WorkoutSessionsCompanion.insert(
            startedAt: DateTime(2026, 11, 2, 18),
            endedAt: Value(DateTime(2026, 11, 2, 19)),
          ),
        );
    final preview = await repo.preview(ImportSource.hevy, workouts);
    expect(preview.newWorkouts, 1);
    expect(preview.overlapping, 1);
  });

  test('undo removes exactly the imported sessions and their sets', () async {
    final outcome = await repo.importWorkouts(ImportSource.hevy, workouts);
    final removed = await repo.undo(outcome.sessionUuids);

    expect(removed, 2);
    expect(await db.select(db.workoutSessions).get(), isEmpty);
    expect(await db.select(db.setEntries).get(), isEmpty);

    final reimport = await repo.importWorkouts(ImportSource.hevy, workouts);
    expect(reimport.workouts, 2, reason: 'undone workouts can come back');
  });

  ImportedWorkout push() => workouts.firstWhere((w) => w.title == 'Push');

  // The same workout as a later export of the source app might describe it.
  ImportedWorkout changed(
    ImportedWorkout workout, {
    String? title,
    Duration shift = Duration.zero,
  }) => ImportedWorkout(
    title: title ?? workout.title,
    startedAt: workout.startedAt.add(shift),
    endedAt: workout.endedAt.add(shift),
    description: workout.description,
    exercises: workout.exercises,
  );

  test('a workout renamed in a later export is not imported twice', () async {
    await repo.importWorkouts(ImportSource.hevy, workouts);

    final preview = await repo.preview(ImportSource.hevy, [
      changed(push(), title: 'Push A'),
    ]);

    expect(preview.newWorkouts, 0);
    expect(preview.alreadyImported, 1);
  });

  test(
    'a workout whose times moved by under a minute is not imported twice',
    () async {
      await repo.importWorkouts(ImportSource.hevy, workouts);

      final preview = await repo.preview(ImportSource.hevy, [
        changed(push(), shift: const Duration(seconds: 30)),
      ]);

      expect(preview.newWorkouts, 0);
      expect(preview.alreadyImported, 1);
    },
  );

  test('a different workout a few minutes later still imports', () async {
    await repo.importWorkouts(ImportSource.hevy, workouts);

    final preview = await repo.preview(ImportSource.hevy, [
      changed(push(), shift: const Duration(minutes: 10)),
    ]);

    expect(preview.newWorkouts, 1);
    expect(preview.alreadyImported, 0);
  });

  test('importing again after undo brings the workouts back', () async {
    final outcome = await repo.importWorkouts(ImportSource.hevy, workouts);
    await repo.undo(outcome.sessionUuids);

    final again = await repo.importWorkouts(ImportSource.hevy, [
      changed(push(), title: 'Push A'),
    ]);

    expect(again.workouts, 1);
  });

  group('health entries', () {
    // Same evening as the "Push" workout of the export (18:32 to 19:24).
    HealthWorkout health(
      String id, {
      DateTime? start,
      Duration length = const Duration(minutes: 50),
      String activity = 'Strength training',
      int? kcal = 320,
    }) {
      final from = start ?? DateTime(2026, 11, 20, 18, 30);
      return HealthWorkout(
        id: id,
        activity: activity,
        start: from,
        end: from.add(length),
        kcal: kcal,
        appId: 'com.strava',
        appName: 'Strava',
      );
    }

    Future<void> logSession(DateTime start, {DateTime? end}) async {
      await db
          .into(db.workoutSessions)
          .insert(
            WorkoutSessionsCompanion.insert(
              startedAt: start,
              endedAt: Value(end),
            ),
          );
    }

    test('become finished sessions with their calories and no sets', () async {
      final outcome = await repo.importWorkouts(ImportSource.appleHealth, [
        health('a').toImported(),
      ]);

      expect(outcome.workouts, 1);
      expect(outcome.sets, 0);
      final session = await db.select(db.workoutSessions).getSingle();
      expect(session.name, 'Strength training');
      expect(session.caloriesBurned, 320);
      expect(session.endedAt, DateTime(2026, 11, 20, 19, 20));
      expect(importSourceOf(session.notes), ImportSource.appleHealth);
      expect(session.notes, contains('Recorded by Strava'));
      expect(await db.select(db.workoutExercises).get(), isEmpty);
    });

    test('skip what any session already covers, imports included', () async {
      await repo.importWorkouts(ImportSource.hevy, [push()]);
      await logSession(
        DateTime(2026, 11, 21, 7),
        end: DateTime(2026, 11, 21, 8),
      );
      await logSession(DateTime(2026, 12, 2, 11));

      final preview = await repo.preview(ImportSource.appleHealth, [
        health('hevy', start: push().startedAt).toImported(),
        health('logged', start: DateTime(2026, 11, 21, 7, 5)).toImported(),
        health('running', start: DateTime(2026, 12, 2, 11, 5)).toImported(),
        health('free').toImported(),
      ]);

      expect(preview.overlapping, 3);
      expect(preview.fresh.map((w) => w.externalId), ['free']);
    });

    test('a workout left unfinished days ago blocks nothing', () async {
      await logSession(DateTime(2026, 11, 1, 9));

      final preview = await repo.preview(ImportSource.appleHealth, [
        health('later').toImported(),
      ]);

      expect(preview.newWorkouts, 1);
    });

    test('are not imported twice, and undo removes them', () async {
      final outcome = await repo.importWorkouts(ImportSource.appleHealth, [
        health('a').toImported(),
      ]);

      final preview = await repo.preview(ImportSource.appleHealth, [
        health('a').toImported(),
      ]);
      expect(preview.alreadyImported, 1);

      expect(await repo.undo(outcome.sessionUuids), 1);
      expect(await db.select(db.workoutSessions).get(), isEmpty);
    });

    test('are replaced by a later import of the same workout', () async {
      await repo.importWorkouts(ImportSource.appleHealth, [
        health('same', start: push().startedAt).toImported(),
        health('other').toImported(),
      ]);

      final preview = await repo.preview(ImportSource.hevy, [push()]);
      expect(preview.newWorkouts, 1);
      expect(preview.replacedSummaries, 1);
      await repo.importWorkouts(ImportSource.hevy, [push()]);

      final sessions = await db.select(db.workoutSessions).get();
      expect(sessions.map((s) => s.name).toList()..sort(), [
        'Push',
        'Strength training',
      ]);
    });

    group('replace review', () {
      Future<int> summaryId() async => (await (db.select(
        db.workoutSessions,
      )..where((s) => s.name.equals('Strength training'))).getSingle()).id;

      Future<List<String?>> names() async =>
          ((await db.select(db.workoutSessions).get())
                ..sort((a, b) => a.startedAt.compareTo(b.startedAt)))
              .map((s) => s.name)
              .toList();

      setUp(() async {
        await repo.importWorkouts(ImportSource.appleHealth, [
          health('same', start: push().startedAt).toImported(),
        ]);
      });

      test('the preview pairs the summary with its workout and touches '
          'nothing', () async {
        final preview = await repo.preview(ImportSource.hevy, [push()]);

        final pair = preview.replacePairs.single;
        expect(pair.summary.title, 'Strength training');
        expect(pair.summary.caloriesKcal, 320);
        expect(pair.replacement.title, 'Push');
        expect(preview.replacedSummaries, 1);
        expect(await names(), ['Strength training']);
      });

      test('replace swaps the summary for the workout', () async {
        final id = await summaryId();
        final outcome = await repo.importWorkouts(
          ImportSource.hevy,
          [push()],
          choices: {id: ReplaceChoice.replace},
        );

        expect(outcome.workouts, 1);
        expect(await names(), ['Push']);
      });

      test('keep both adds the workout beside the summary', () async {
        final id = await summaryId();
        final outcome = await repo.importWorkouts(
          ImportSource.hevy,
          [push()],
          choices: {id: ReplaceChoice.keepBoth},
        );

        expect(outcome.workouts, 1);
        expect(await names(), ['Strength training', 'Push']);
      });

      test('skip imports nothing for the pair and creates nothing', () async {
        final id = await summaryId();
        final outcome = await repo.importWorkouts(
          ImportSource.hevy,
          [push()],
          choices: {id: ReplaceChoice.skip},
        );

        expect(outcome.workouts, 0);
        expect(outcome.skipped, 1);
        expect(outcome.createdExercises, isEmpty);
        expect(await names(), ['Strength training']);
      });

      test('with no choices an import replaces, as it always did', () async {
        await repo.importWorkouts(ImportSource.hevy, [push()]);

        expect(await names(), ['Push']);
      });

      test('workouts outside any pair import whatever is chosen', () async {
        final id = await summaryId();
        final legs = workouts.firstWhere((w) => w.title == 'Legs');
        final outcome = await repo.importWorkouts(
          ImportSource.hevy,
          [push(), legs],
          choices: {id: ReplaceChoice.skip},
        );

        expect(outcome.workouts, 1);
        expect(await names(), ['Legs', 'Strength training']);
      });
    });

    test('are kept when only briefly overlapped, or filled in', () async {
      final first = await repo.importWorkouts(ImportSource.appleHealth, [
        health(
          'brief',
          start: push().endedAt.subtract(const Duration(minutes: 5)),
        ).toImported(),
        health('filled', start: DateTime(2025, 1, 14, 6)).toImported(),
      ]);
      final filled =
          (await (db.select(db.workoutSessions)..where(
                    (s) => s.sessionUuid.equals(first.sessionUuids.first),
                  ))
                  .get())
              .single;
      await db
          .into(db.workoutExercises)
          .insert(
            WorkoutExercisesCompanion.insert(
              sessionId: filled.id,
              exerciseId: await exerciseIdForSlug('barbell-bench-press'),
              orderIndex: 0,
            ),
          );

      await repo.importWorkouts(ImportSource.hevy, workouts);

      expect(await db.select(db.workoutSessions).get(), hasLength(4));
    });
  });
}
