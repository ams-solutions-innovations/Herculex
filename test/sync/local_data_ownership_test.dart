import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/data/local/local_data_wipe.dart';
import 'package:herculex/data/sync/preferences/synced_preferences_bridge.dart';
import 'package:herculex/data/sync/sync_service.dart';
import 'package:herculex/data/sync/sync_table_specs.dart';
import 'package:herculex/features/auth/data/local_reference_rewriter.dart';
import 'package:herculex/features/workouts/data/templates_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_sync_backend_service.dart';

/// Whose data is on the phone, and the two things that can happen to it when a
/// different account signs in: it moves into that account, or it goes.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const a = 'user-a';
  const b = 'user-b';

  late AppDatabase db;
  late FakeSyncBackendService backend;
  late SharedPreferences prefs;
  late Directory docs;
  late SyncService sync;
  late int wipes;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    db = AppDatabase.forTesting(NativeDatabase.memory());
    backend = FakeSyncBackendService();
    docs = await Directory.systemTemp.createTemp('hx_move');
    wipes = 0;
    sync = SyncService(
      db: db,
      backend: backend,
      wipeLocalUserData: () async {
        wipes++;
        await wipeAllLocalUserData(db, documentsDirectory: docs);
      },
      rewriteOutsideDatabase: LocalReferenceRewriter(
        preferences: prefs,
        documentsDirectory: () async => docs,
      ).rewrite,
    );
  });

  tearDown(() async {
    await sync.dispose();
    backend.close();
    await db.close();
    if (docs.existsSync()) await docs.delete(recursive: true);
  });

  Future<String> uuidOf(String table, int id) async {
    final row = await db
        .customSelect(
          'SELECT sync_uuid FROM $table WHERE id = ?',
          variables: [Variable(id)],
        )
        .getSingle();
    return row.read<String>('sync_uuid');
  }

  Future<int> count(String table) async {
    final row = await db
        .customSelect('SELECT COUNT(*) AS n FROM $table')
        .getSingle();
    return row.read<int>('n');
  }

  File photo(String relativePath) => File('${docs.path}/$relativePath');

  Future<void> writeFile(String relativePath) async {
    final file = photo(relativePath);
    await file.create(recursive: true);
    await file.writeAsString(relativePath);
  }

  /// A workout with a set, a custom exercise, a physique goal with its photos,
  /// and the same ids written as text in a few places.
  Future<Map<String, (String table, int id)>> seed() async {
    final gymId = await db
        .into(db.gyms)
        .insert(GymsCompanion.insert(name: 'Home'));
    final exerciseId = await db
        .into(db.exerciseCatalog)
        .insert(
          ExerciseCatalogCompanion.insert(
            name: 'My press',
            primaryMuscle: 'Chest',
            equipment: 'barbell',
            mechanics: 'compound',
            force: 'push',
            plane: 'horizontal',
            isCustom: const Value(true),
          ),
        );
    final sessionId = await db
        .into(db.workoutSessions)
        .insert(
          WorkoutSessionsCompanion.insert(
            startedAt: DateTime(2026, 12, 1, 18),
            gymId: Value(gymId),
          ),
        );
    final workoutExerciseId = await db
        .into(db.workoutExercises)
        .insert(
          WorkoutExercisesCompanion.insert(
            sessionId: sessionId,
            exerciseId: exerciseId,
            orderIndex: 0,
          ),
        );
    final setId = await db
        .into(db.setEntries)
        .insert(
          SetEntriesCompanion.insert(
            workoutExerciseId: workoutExerciseId,
            setIndex: 0,
            weightKg: 100,
            reps: 5,
          ),
        );
    final goalId = await db
        .into(db.physiqueGoals)
        .insert(PhysiqueGoalsCompanion.insert());
    final goalUuid = await uuidOf('physique_goals', goalId);
    await db
        .into(db.physiquePhotos)
        .insert(
          PhysiquePhotosCompanion.insert(
            goalId: goalId,
            role: 'baseline',
            pose: 'front',
            dateIso: '2026-12-01',
            relativePath: 'physique/$goalUuid/shot.jpg',
          ),
        );
    await writeFile('physique/$goalUuid/shot.jpg');
    await writeFile('physique/$goalUuid/dream.jpg'); // no database row
    final setUuid = await uuidOf('set_entries', setId);
    await db
        .into(db.workoutReportEvents)
        .insert(
          WorkoutReportEventsCompanion.insert(
            sessionId: sessionId,
            kind: 'history_correction',
            detailJson: '{"row":"$setUuid"}',
            occurredAt: DateTime(2026, 12, 1, 19),
          ),
        );
    await prefs.setString('coaching_note', '{"goal":"$goalUuid"}');
    await prefs.setStringList('recent_rows', [setUuid, 'not an id']);
    return {
      'gym': ('gyms', gymId),
      'exercise': ('exercise_catalog', exerciseId),
      'session': ('workout_sessions', sessionId),
      'workoutExercise': ('workout_exercises', workoutExerciseId),
      'set': ('set_entries', setId),
      'goal': ('physique_goals', goalId),
    };
  }

  Future<Map<String, String>> uuids(
    Map<String, (String table, int id)> rows,
  ) async => {
    for (final entry in rows.entries)
      entry.key: await uuidOf(entry.value.$1, entry.value.$2),
  };

  group('the Archive folder', () {
    test('an empty one is not moved: the account has its own', () async {
      final templates = TemplatesRepository(db);
      await sync.claimLocalDatabaseFor(a);
      await templates.ensureArchiveFolder();
      await templates.createFolder(name: 'Push days');

      await sync.adoptLocalData(b);

      final folders = await db.select(db.workoutFolders).get();
      expect(folders.map((f) => f.name), ['Push days']);
    });

    test('one with templates in it is moved with them', () async {
      final templates = TemplatesRepository(db);
      await sync.claimLocalDatabaseFor(a);
      final archive = await templates.ensureArchiveFolder();
      await templates.createTemplate(name: 'Old plan', folderId: archive.id);

      await sync.adoptLocalData(b);

      expect(await db.select(db.workoutFolders).get(), hasLength(1));
      expect(
        (await db.select(db.workoutTemplates).getSingle()).folderId,
        archive.id,
      );
    });
  });

  group('what is on the phone', () {
    Future<LocalOwnershipState> inspect(String uid, {bool profile = false}) =>
        sync.inspectLocalOwnership(uid, hasProfile: profile);

    test('a freshly created database counts as empty', () async {
      expect(await inspect(a), LocalOwnershipState.unclaimedEmpty);
      await sync.claimLocalDatabaseFor(a);
      expect(await inspect(b), LocalOwnershipState.otherAccountEmpty);
    });

    test('this account is this account, data or not', () async {
      await sync.claimLocalDatabaseFor(a);
      await seed();
      expect(await inspect(a, profile: true), LocalOwnershipState.thisAccount);
    });

    test('the Archive folder the app makes on its own is not data', () async {
      await TemplatesRepository(db).ensureArchiveFolder();

      expect(await inspect(a), LocalOwnershipState.unclaimedEmpty);
    });

    test('a folder of their own, or a template, is data', () async {
      final templates = TemplatesRepository(db);
      await templates.createFolder(name: 'Push days');
      expect(await inspect(a), LocalOwnershipState.unclaimedData);

      await db.delete(db.workoutFolders).go();
      final archive = await templates.ensureArchiveFolder();
      await templates.createTemplate(name: 'Old plan', folderId: archive.id);
      expect(await inspect(a), LocalOwnershipState.unclaimedData);
    });

    test('a profile alone is data', () async {
      expect(
        await inspect(a, profile: true),
        LocalOwnershipState.unclaimedData,
      );
    });

    test('a custom exercise is data; the bundled catalogue is not', () async {
      await db
          .into(db.exerciseCatalog)
          .insert(
            ExerciseCatalogCompanion.insert(
              name: 'My press',
              primaryMuscle: 'Chest',
              equipment: 'barbell',
              mechanics: 'compound',
              force: 'push',
              plane: 'horizontal',
              isCustom: const Value(true),
            ),
          );
      expect(await inspect(a), LocalOwnershipState.unclaimedData);
    });

    test('a record that never syncs is data too', () async {
      await db
          .into(db.achievements)
          .insert(
            AchievementsCompanion.insert(
              id: 'first_workout',
              unlockedAt: DateTime(2026, 12, 1),
            ),
          );
      await sync.claimLocalDatabaseFor(a);
      expect(await inspect(b), LocalOwnershipState.otherAccountData);
    });

    test('looking writes nothing', () async {
      await seed();
      await inspect(a);
      expect(await sync.claimLocalDatabaseFor(b), LocalOwnership.adopted);
    });

    test('every synced table is looked at and wiped', () {
      final covered = {...fullyClearedTables, ...catalogueTables};
      expect(syncTableOrder.where((t) => !covered.contains(t)), isEmpty);
    });
  });

  group('moving the data into another account', () {
    test('every synced row gets a new id and keeps its parent', () async {
      await sync.claimLocalDatabaseFor(a);
      final rows = await seed();
      final before = await uuids(rows);

      await sync.adoptLocalData(b);

      final after = await uuids(rows);
      for (final key in rows.keys) {
        expect(after[key], isNot(before[key]), reason: key);
        expect(after[key], movedSyncUuid(b, before[key]!), reason: key);
      }
      final joined = await db
          .customSelect(
            'SELECT s.sync_uuid AS u FROM set_entries e '
            'JOIN workout_exercises x ON x.id = e.workout_exercise_id '
            'JOIN workout_sessions s ON s.id = x.session_id',
          )
          .getSingle();
      expect(joined.read<String>('u'), after['session']);
      expect(wipes, 0);
    });

    test('everything is queued for the new account and nothing else', () async {
      await sync.claimLocalDatabaseFor(a);
      final rows = await seed();
      final before = await uuids(rows);

      await sync.adoptLocalData(b);

      final queued = (await db.select(db.pendingSyncOps).get())
          .map((op) => op.entityId)
          .toSet();
      expect(queued, containsAll((await uuids(rows)).values));
      expect(queued.intersection(before.values.toSet()), isEmpty);
      expect(
        await sync.inspectLocalOwnership(b, hasProfile: false),
        LocalOwnershipState.thisAccount,
      );
      expect(await sync.firstPullCompleted(), isFalse);
    });

    test('the upload carries the parent links', () async {
      await sync.claimLocalDatabaseFor(a);
      final rows = await seed();
      await sync.adoptLocalData(b);

      await sync.start(b);

      final uploaded = backend.remoteRows['set_entries']!.single;
      expect(uploaded['user_id'], b);
      expect(
        uploaded['workout_exercise_id'],
        (await uuids(rows))['workoutExercise'],
      );
    });

    test('ids written as text follow, and so do the photo folders', () async {
      await sync.claimLocalDatabaseFor(a);
      final rows = await seed();
      final before = await uuids(rows);

      await sync.adoptLocalData(b);

      final after = await uuids(rows);
      final event = (await db.select(db.workoutReportEvents).get()).single;
      expect(event.detailJson, '{"row":"${after['set']}"}');
      expect(prefs.getString('coaching_note'), '{"goal":"${after['goal']}"}');
      expect(prefs.getStringList('recent_rows'), [after['set'], 'not an id']);
      final row = (await db.select(db.physiquePhotos).get()).single;
      expect(row.relativePath, 'physique/${after['goal']}/shot.jpg');
      expect(photo(row.relativePath).existsSync(), isTrue);
      expect(photo('physique/${after['goal']}/dream.jpg').existsSync(), isTrue);
      expect(
        Directory('${docs.path}/physique/${before['goal']}').existsSync(),
        isFalse,
      );
    });

    test('a move cut off half way leaves the old owner, and the next one '
        'ends the same', () async {
      await sync.claimLocalDatabaseFor(a);
      final rows = await seed();
      final before = await uuids(rows);

      await expectLater(
        sync.adoptLocalData(
          b,
          writePreferenceRows: () async => throw StateError('killed'),
        ),
        throwsStateError,
      );

      expect(await uuids(rows), before);
      expect(
        await sync.inspectLocalOwnership(b, hasProfile: false),
        LocalOwnershipState.otherAccountData,
      );

      await sync.adoptLocalData(b);

      final after = await uuids(rows);
      expect(after['set'], movedSyncUuid(b, before['set']!));
      expect(prefs.getString('coaching_note'), '{"goal":"${after['goal']}"}');
      expect(photo('physique/${after['goal']}/shot.jpg').existsSync(), isTrue);
    });

    test('a preference row gets the new account’s id for its key; deleted '
        'ones are dropped', () async {
      await sync.claimLocalDatabaseFor(a);
      for (final (key, deleted) in [('goals_a', false), ('goals_b', true)]) {
        await db
            .into(db.userPreferences)
            .insert(
              UserPreferencesCompanion.insert(
                prefKey: key,
                valueJson: '{"t":"s","v":"1"}',
                syncUuid: Value(SyncedPreferencesBridge.syncUuidFor(a, key)),
                deletedAt: Value(deleted ? DateTime(2026, 12, 1) : null),
              ),
            );
      }

      await sync.adoptLocalData(b);

      final left = (await db.select(db.userPreferences).get()).single;
      expect(left.prefKey, 'goals_a');
      expect(left.syncUuid, SyncedPreferencesBridge.syncUuidFor(b, 'goals_a'));
    });
  });

  group('keeping the accounts separate', () {
    test(
      'wipes and records the new owner, even for never-owned data',
      () async {
        await seed();

        await sync.switchLocalDataTo(b);

        expect(wipes, 1);
        expect(await count('workout_sessions'), 0);
        expect(
          await sync.inspectLocalOwnership(b, hasProfile: false),
          LocalOwnershipState.thisAccount,
        );
      },
    );
  });

  test('start() never takes over another account’s data', () async {
    await sync.claimLocalDatabaseFor(a);
    await seed();

    await sync.start(b);

    expect(wipes, 0);
    expect(await count('workout_sessions'), 1);
    expect(sync.state.phase, SyncPhase.disabled);
    expect(backend.upsertCalls, isEmpty);
  });
}
