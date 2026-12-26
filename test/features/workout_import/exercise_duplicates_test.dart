import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/app/synced_preferences.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/data/local/exercise_importer.dart';
import 'package:herculex/features/workout_import/application/exercise_duplicates_providers.dart';
import 'package:herculex/features/workout_import/data/exercise_duplicates_repository.dart';
import 'package:herculex/features/workout_import/data/workout_import_repository.dart';
import 'package:herculex/features/workout_import/domain/import_exercise_resolver.dart';
import 'package:herculex/features/workout_import/domain/imported_workout.dart';
import 'package:herculex/features/workout_import/presentation/exercise_duplicates_sheet.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/features/workouts/data/exercise_history_repository.dart';
import 'package:herculex/features/workouts/data/merged_exercises.dart';
import 'package:herculex/features/workouts/data/own_one_rep_max.dart';
import 'package:herculex/features/workouts/data/workouts_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
import '../../support/test_database.dart';
import '../workouts/support/exercise_history_seed.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final clock = FakeClock(DateTime(2026, 12, 26, 12));
  late AppDatabase db;
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    db = await openTestDatabase();
    await ExerciseImporter.runFromJson(
      db,
      File('assets/data/exercises.json').readAsStringSync(),
    );
  });
  tearDown(() => db.close());

  WorkoutImportRepository import() => WorkoutImportRepository(
    db,
    WorkoutsRepository(db, clock),
    merged: MergedExercises.read(prefs),
  );
  ExerciseDuplicatesRepository repo() => ExerciseDuplicatesRepository(
    db,
    prefs,
    import(),
    ExerciseHistoryRepository(db, clock),
  );

  Future<ExerciseCatalogData> custom(String name) async {
    final id = await db
        .into(db.exerciseCatalog)
        .insert(
          ExerciseCatalogCompanion.insert(
            name: name,
            primaryMuscle: 'Shoulders',
            equipment: 'Kettlebell',
            mechanics: 'compound',
            force: 'push',
            plane: 'vertical',
            modality: const Value('kettlebell'),
            isCustom: const Value(true),
          ),
        );
    return (db.select(
      db.exerciseCatalog,
    )..where((t) => t.id.equals(id))).getSingle();
  }

  Future<ExerciseCatalogData> bySlug(String slug) => (db.select(
    db.exerciseCatalog,
  )..where((t) => t.slug.equals(slug))).getSingle();

  Future<int> uses(String table, int exerciseId) async =>
      (await db
              .customSelect(
                'SELECT COUNT(*) AS c FROM $table WHERE exercise_id = ?',
                variables: [Variable<int>(exerciseId)],
              )
              .getSingle())
          .read<int>('c');

  Future<void> addToTemplate(int exerciseId) async {
    final template = await db
        .into(db.workoutTemplates)
        .insert(WorkoutTemplatesCompanion.insert(name: 'Kettlebells'));
    await db
        .into(db.templateExercises)
        .insert(
          TemplateExercisesCompanion.insert(
            templateId: template,
            exerciseId: exerciseId,
            orderIndex: 0,
            targetSets: const Value(3),
          ),
        );
  }

  test('finds the exercises the catalogue has under another name', () async {
    const expected = {
      'Kettlebell Goblet Squat': 'goblet-squat',
      'Kettlebell Bent Over Row': 'kettlebell-row',
      'Kettlebell Shoulder Press': 'kettlebell-overhead-press',
      'Kettlebel Upright Row': 'kettlebell-upright-row',
      'Pullover (Dumbbell)': 'dumbbell-pullover',
      'Triceps Extension (Dumbbell)': 'overhead-dumbbell-tricep',
    };
    for (final name in expected.keys) {
      await custom(name);
    }
    await custom('My very own move');

    final found = {for (final d in await repo().find()) d.own.name: d};
    expect({
      for (final d in found.values) d.own.name: d.options.single.slug,
    }, expected);
  });

  test('a thruster is never decided for the member', () async {
    await custom('Thruster (Kettlebell)');
    final found = (await repo().find()).single;
    expect(found.options.map((o) => o.slug), [
      'kettlebell-thruster',
      'kettlebell-push-press',
    ]);
  });

  test('moves workouts, templates and the own best, and back', () async {
    final own = await custom('Kettlebell Shoulder Press');
    final target = await bySlug('kettlebell-overhead-press');
    for (final day in [1, 8]) {
      await seedWorkout(
        db,
        exerciseId: own.id,
        start: DateTime(2026, 12, day, 18),
        sets: [work(16, 10)],
      );
    }
    await seedWorkout(
      db,
      exerciseId: own.id,
      start: DateTime(2026, 12, 26, 11),
      sets: [work(16, 10)],
      finished: false,
    );
    await addToTemplate(own.id);
    await OwnOneRepMaxes.save(prefs, own, 28);

    final duplicate = (await repo().find()).single;
    expect((duplicate.workouts, duplicate.templates), (3, 1));
    await repo().merge(duplicate.own, duplicate.options.single);

    expect(await uses('workout_exercises', own.id), 0);
    expect(await uses('workout_exercises', target.id), 3);
    expect(await uses('template_exercises', target.id), 1);
    expect(OwnOneRepMaxes.read(prefs).of(target), 28);
    expect(MergedExercises.read(prefs).isHidden(own.syncUuid), isTrue);
    expect(await repo().find(), isEmpty);

    await repo().undo(MergedExercises.read(prefs).merged.single);
    expect(await uses('workout_exercises', own.id), 3);
    expect(await uses('template_exercises', own.id), 1);
    expect(await uses('workout_exercises', target.id), 0);
    expect(MergedExercises.read(prefs).isHidden(own.syncUuid), isFalse);
    expect(await repo().find(), hasLength(1));
  });

  test('undo leaves what the app exercise had before alone', () async {
    final own = await custom('Kettlebell Shoulder Press');
    final target = await bySlug('kettlebell-overhead-press');
    await addToTemplate(target.id);
    await addToTemplate(own.id);
    await repo().merge(own, target);
    expect(await uses('template_exercises', target.id), 2);
    await repo().undo(MergedExercises.read(prefs).merged.single);
    expect(await uses('template_exercises', target.id), 1);
    expect(await uses('template_exercises', own.id), 1);
  });

  test('an edited workout refuses the undo and nothing changes', () async {
    final own = await custom('Kettlebell Shoulder Press');
    final target = await bySlug('kettlebell-overhead-press');
    await seedWorkout(
      db,
      exerciseId: own.id,
      start: DateTime(2026, 12, 1, 18),
      sets: [work(16, 10)],
    );
    await addToTemplate(own.id);
    await repo().merge(own, target);
    await db
        .update(db.setEntries)
        .write(const SetEntriesCompanion(reps: Value(12)));

    await expectLater(
      repo().undo(MergedExercises.read(prefs).merged.single),
      throwsStateError,
    );
    expect(await uses('template_exercises', target.id), 1);
    expect(MergedExercises.read(prefs).isHidden(own.syncUuid), isTrue);
  });

  test('the next paste with the old name goes to the chosen one', () async {
    final own = await custom('Thruster (Kettlebell)');
    final push = await bySlug('kettlebell-push-press');
    Future<Object> resolve() async => ImportExerciseResolver(
      await import().catalog(),
    ).resolve(ImportSource.hevy, 'Thruster (Kettlebell)', const []);

    expect(((await resolve()) as MatchedExercise).exerciseId, own.id);
    await repo().merge(own, push);
    expect(((await resolve()) as MatchedExercise).exerciseId, push.id);
  });

  test('kept apart is not offered again, and still shows', () async {
    final own = await custom('Kettlebell Shoulder Press');
    await repo().keepSeparate(own);
    expect(await repo().find(), isEmpty);
    final decided = MergedExercises.read(prefs);
    expect(decided.isHidden(own.syncUuid), isFalse);
    expect(decided.merged, isEmpty);
  });

  test('follows the account, and a broken value is ignored', () async {
    final own = await custom('Kettlebell Shoulder Press');
    await repo().keepSeparate(own);
    expect(SyncedPreferenceKeys.isSynced(prefs.getKeys().single), isTrue);
    await prefs.setString(prefs.getKeys().single, 'nonsense');
    expect(MergedExercises.read(prefs).isDecided(own.syncUuid), isFalse);
  });

  test('a merged exercise is gone from search', () async {
    final own = await custom('Kettlebell Shoulder Press');
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        sharedPreferencesProvider.overrideWithValue(prefs),
        clockProvider.overrideWithValue(clock),
      ],
    );
    addTearDown(container.dispose);
    await repo().merge(own, await bySlug('kettlebell-overhead-press'));
    const filter = ExerciseCatalogFilter(query: 'kettlebell shoulder press');
    container.listen(exerciseSearchProvider(filter), (_, _) {});
    await container.read(exerciseCatalogSnapshotProvider.future);
    final names = container
        .read(exerciseSearchProvider(filter))
        .requireValue
        .map((e) => e.name);
    expect(names, isNot(contains('Kettlebell Shoulder Press')));
    expect(names, contains((await bySlug('kettlebell-overhead-press')).name));
  });

  group('sheet', () {
    late _FakeRepository fake;

    Future<void> pump(
      WidgetTester tester,
      List<ExerciseDuplicate> found,
    ) async {
      fake = _FakeRepository();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            exerciseDuplicatesRepositoryProvider.overrideWithValue(fake),
            exerciseDuplicatesProvider.overrideWith((ref) async => found),
          ],
          child: const MaterialApp(
            home: Scaffold(body: ExerciseDuplicatesRow()),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('a thruster waits for an answer', (tester) async {
      final found = (await tester.runAsync(() async {
        await custom('Thruster (Kettlebell)');
        return repo().find();
      }))!;
      await pump(tester, found);
      await tester.tap(find.text('Same exercise twice?'));
      await tester.pumpAndSettle();

      expect(find.text('Which one do you do?'), findsOneWidget);
      final button = find.byType(FilledButton);
      expect(tester.widget<FilledButton>(button).onPressed, isNull);

      await tester.tap(find.text('Small knee dip, then press overhead'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Combine 1 exercise'));
      await tester.pumpAndSettle();
      expect(fake.merges, ['Thruster (Kettlebell) > kettlebell-push-press']);
    });

    testWidgets('an unticked one stays as it is', (tester) async {
      final found = (await tester.runAsync(() async {
        await custom('Kettlebell Shoulder Press');
        await custom('Kettlebell Bent Over Row');
        return repo().find();
      }))!;
      await pump(tester, found);
      await tester.tap(find.text('Same exercise twice?'));
      await tester.pumpAndSettle();
      expect(find.text('Combine 2 exercises'), findsOneWidget);

      await tester.tap(
        find.bySemanticsLabel('Combine Kettlebell Bent Over Row'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Combine 1 exercise'));
      await tester.pumpAndSettle();
      expect(fake.merges, [
        'Kettlebell Shoulder Press > kettlebell-overhead-press',
      ]);
    });

    testWidgets('nothing to say, no row', (tester) async {
      await pump(tester, const []);
      expect(find.byIcon(Icons.call_merge_rounded), findsNothing);
    });
  });
}

class _FakeRepository implements ExerciseDuplicatesRepository {
  final merges = <String>[];

  @override
  Future<void> merge(
    ExerciseCatalogData own,
    ExerciseCatalogData target,
  ) async => merges.add('${own.name} > ${target.slug}');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
