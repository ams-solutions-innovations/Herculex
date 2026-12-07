import 'dart:io';

import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/data/local/exercise_importer.dart';
import 'package:herculex/features/workout_import/data/hevy_routines_repository.dart';
import 'package:herculex/features/workout_import/data/workout_import_repository.dart';
import 'package:herculex/features/workout_import/domain/hevy_csv.dart';
import 'package:herculex/features/workout_import/domain/imported_workout.dart';
import 'package:herculex/features/workout_import/presentation/hevy_routines_panel.dart';
import 'package:herculex/features/workouts/data/templates_repository.dart';
import 'package:herculex/features/workouts/data/workouts_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
import '../../support/test_database.dart';

// "Push" twice (the second heavier, with one set more), "Legs" and "Pull" once.
const _csv = '''
"title","start_time","end_time","description","exercise_title","superset_id","exercise_notes","set_index","set_type","weight_kg","reps","distance_km","duration_seconds","rpe"
"Push","Nov 2, 2026, 6:00 PM","Nov 2, 2026, 7:00 PM","","Bench Press (Barbell)",,"",0,"normal",70,8,,,
"Push","Nov 9, 2026, 6:00 PM","Nov 9, 2026, 7:00 PM","Heavy day","Bench Press (Barbell)",,"",0,"normal",80,5,,,
"Push","Nov 9, 2026, 6:00 PM","Nov 9, 2026, 7:00 PM","Heavy day","Bench Press (Barbell)",,"",1,"normal",82.5,4,,,
"Legs","Nov 4, 2026, 6:00 PM","Nov 4, 2026, 7:00 PM","","Squat (Barbell)",,"",0,"normal",100,5,,,
"Pull","Nov 5, 2026, 6:00 PM","Nov 5, 2026, 7:00 PM","","Pull Up",,"",0,"normal",,8,,,
''';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final clock = FakeClock(DateTime(2026, 12, 2, 12));
  late AppDatabase db;
  late HevyRoutinesRepository repo;

  setUp(() async {
    db = await openTestDatabase();
    await ExerciseImporter.runFromJson(
      db,
      File('assets/data/exercises.json').readAsStringSync(),
    );
    await WorkoutImportRepository(
      db,
      WorkoutsRepository(db, clock),
    ).importWorkouts(ImportSource.hevy, parseHevyCsv(_csv));
    // "Legs" is a template already; a workout logged here is not offered.
    await db
        .into(db.workoutTemplates)
        .insert(WorkoutTemplatesCompanion.insert(name: 'legs'));
    await db
        .into(db.workoutSessions)
        .insert(
          WorkoutSessionsCompanion.insert(
            name: const Value('Arms'),
            startedAt: DateTime(2026, 11, 10, 18),
            endedAt: Value(DateTime(2026, 11, 10, 19)),
          ),
        );
    repo = HevyRoutinesRepository(db, TemplatesRepository(db));
  });

  tearDown(() => db.close());

  test('offers each Hevy title once, newest first, minus templates', () async {
    final routines = await repo.read();

    expect(routines.offered.map((r) => r.title), ['Push', 'Pull']);
    expect(routines.offered.first.times, 2);
    expect(routines.offered.first.lastDone, DateTime(2026, 11, 9, 18));
    expect(routines.offered.first.exercises, 1);
    expect(routines.alreadyTemplates, 1);
  });

  test('a template takes the sets of the last time, not the marker', () async {
    final push = (await repo.read()).offered.first;

    await repo.saveAsTemplates([push]);

    final template = await (db.select(
      db.workoutTemplates,
    )..where((t) => t.name.equals('Push'))).getSingle();
    expect(template.notes, 'Heavy day');
    final sets = await (db.select(
      db.templateSets,
    )..orderBy([(t) => OrderingTerm(expression: t.setOrder)])).get();
    expect(sets.map((s) => s.targetReps), [5, 4]);
    expect(sets.map((s) => s.targetWeightKg), [80, 82.5]);

    final after = await repo.read();
    expect(after.offered.map((r) => r.title), ['Pull']);
    expect(after.alreadyTemplates, 2);
  });

  testWidgets('nothing is made until it is ticked and confirmed', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(clock),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: HevyRoutinesPanel()),
          ),
        ),
      ),
    );
    Future<List<String>> templates() async =>
        (await db.select(db.workoutTemplates).get())
            .map((t) => t.name)
            .toList();
    try {
      await tester.pumpAndSettle();

      expect(find.text('Push'), findsOneWidget);
      expect(find.textContaining('2× · last Mon, Nov 9'), findsOneWidget);
      expect(find.text('1 already saved as templates.'), findsOneWidget);
      await tester.tap(find.text('Create templates'));
      await tester.pumpAndSettle();
      expect(await templates(), ['legs'], reason: 'nothing ticked');

      await tester.tap(find.text('Push'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create 1 template'));
      await tester.pumpAndSettle();

      expect(await templates(), ['legs', 'Push']);
      expect(find.text('Push'), findsNothing);
      expect(find.text('Pull'), findsOneWidget);
    } finally {
      // Drift streams must be gone before the database closes.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle(const Duration(seconds: 8));
    }
  });
}
