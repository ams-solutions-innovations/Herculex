import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/nutrition/data/wear_sync_service.dart';
import 'package:herculex/features/workouts/data/accessories_repository.dart';
import 'package:herculex/features/workouts/data/templates_repository.dart';
import 'package:herculex/features/workouts/data/wear_workout_sync_service.dart';
import 'package:herculex/features/workouts/data/workouts_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/test_database.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;
  late WorkoutsRepository repo;
  late TemplatesRepository templates;
  late ProviderContainer container;
  late WearWorkoutSyncService service;
  late Map<String, Map<Object?, Object?>> sent;
  late int bench;
  late int templateId;
  const channel = MethodChannel(WearSyncService.channelName);

  setUp(() async {
    WearSyncService.resetForTesting();
    sent = {};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.arguments is Map) sent[call.method] = call.arguments as Map;
          return null;
        });
    SharedPreferences.setMockInitialValues({'workout_rpe_enabled_v1': false});
    db = await openTestDatabase();
    repo = WorkoutsRepository(db, const SystemClock());
    templates = TemplatesRepository(db);
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        sharedPreferencesProvider.overrideWithValue(
          await SharedPreferences.getInstance(),
        ),
      ],
    );
    service = WearWorkoutSyncService(
      repo,
      WearSyncService(),
      db,
      container.read(Provider<Ref>((ref) => ref)),
    );
    bench = await db
        .into(db.exerciseCatalog)
        .insert(
          ExerciseCatalogCompanion.insert(
            name: 'Payload Bench',
            slug: const Value('payload-bench'),
            primaryMuscle: 'Chest',
            equipment: 'Barbell',
            mechanics: 'compound',
            force: 'push',
            plane: 'horizontal',
          ),
        );
    templateId = (await templates.createTemplate(name: 'Push A')).id;
    await templates.addExerciseToTemplate(
      templateId: templateId,
      exerciseId: bench,
      targetSets: 1,
      targetRestSeconds: 150,
    );

    // One finished workout: 80 kg for 8.
    final past = await repo.startSession(sessionUuid: 'payload-past');
    final row = await repo.addExerciseToSession(
      sessionId: past,
      exerciseId: bench,
    );
    await repo.addSet(
      workoutExerciseId: row,
      weightKg: 80,
      reps: 8,
      isCompleted: true,
    );
    await repo.endSession(past);
  });

  tearDown(() async {
    debugDefaultTargetPlatformOverride = null;
    service.dispose();
    container.dispose();
    await db.close();
    WearSyncService.resetForTesting();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Future<Map<String, dynamic>> sendRoutines() async {
    final rows = await db.select(db.templateExercises).get();
    await service.syncTemplatesToWatch(
      await db.select(db.workoutTemplates).get(),
      {templateId: rows},
      {for (final row in rows) row.id: await templates.getTemplateSets(row.id)},
      await db.select(db.exerciseCatalog).get(),
    );
    final list = jsonDecode(sent['syncWorkouts']!['workouts_json'] as String);
    return (list as List).single as Map<String, dynamic>;
  }

  test('the Apple Watch gets what its screens draw from', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final routine = await sendRoutines();
    expect(routine['routineId'], templateId);
    expect(routine['rpeEnabled'], isFalse);
    final exercise = (routine['exercises'] as List).single as Map;
    expect(exercise['equipment'], 'barbell');
    expect(exercise['restSeconds'], 150);
    expect(exercise['lastWeight'], 80);
    expect(exercise['lastReps'], 8);
    expect(exercise['bestOneRepMaxKg'], greaterThan(95));

    // The running workout carries the same, plus the tools on each set.
    final session = await repo.startSession(sessionUuid: 'payload-live');
    final row = await repo.addExerciseToSession(
      sessionId: session,
      exerciseId: bench,
    );
    final sets = await repo.watchSetsForWorkoutExercise(row).first;
    final setId = sets.isEmpty
        ? await repo.addSet(workoutExerciseId: row, weightKg: 0, reps: 0)
        : sets.first.id;
    final belt = (await db.select(db.accessories).get()).firstWhere(
      (a) => a.kind == 'belt',
    );
    await AccessoriesRepository(
      db,
    ).toggleSetAccessory(setEntryId: setId, accessoryId: belt.id);

    await service.pushActiveSessionToWatch(
      (await repo.watchActiveSession().first)!,
    );
    final envelope =
        jsonDecode(sent['syncActiveSession']!['session_json'] as String) as Map;
    final payload = envelope['payload'] as Map;
    expect(payload['rpeEnabled'], isFalse);
    final live = (payload['exercises'] as List).single as Map;
    expect((live['template'] as Map)['lastWeight'], 80);
    expect((live['template'] as Map)['equipment'], 'barbell');
    expect(((live['sets'] as List).first as Map)['tools'], ['belt']);
  });

  test(
    'the Apple Watch catalogue says which muscle an exercise trains',
    () async {
      Future<Map<dynamic, dynamic>> pushed(TargetPlatform platform) async {
        debugDefaultTargetPlatformOverride = platform;
        await service.syncCatalogToWatch(
          await db.select(db.exerciseCatalog).get(),
        );
        final list =
            jsonDecode(sent['syncCatalog']!['catalog_json'] as String) as List;
        return list.cast<Map>().firstWhere((e) => e['slug'] == 'payload-bench');
      }

      expect((await pushed(TargetPlatform.iOS))['muscle'], 'Chest');
      // Wear OS has a 100 KB cap on the whole list and does not read it.
      expect(
        (await pushed(TargetPlatform.android)).containsKey('muscle'),
        false,
      );
    },
  );

  test('Wear OS gets none of the extra fields', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final routine = await sendRoutines();
    expect(routine.containsKey('routineId'), isFalse);
    expect(routine.containsKey('rpeEnabled'), isFalse);
    final exercise = (routine['exercises'] as List).single as Map;
    expect(exercise.containsKey('lastWeight'), isFalse);
    expect(exercise.containsKey('equipment'), isFalse);
  });
}
