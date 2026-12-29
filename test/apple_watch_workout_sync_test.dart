import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/nutrition/data/wear_sync_contract.dart';
import 'package:herculex/features/nutrition/data/wear_sync_service.dart';
import 'package:herculex/features/workouts/data/templates_repository.dart';
import 'package:herculex/features/workouts/data/watch_discard_questions.dart';
import 'package:herculex/features/workouts/data/wear_workout_sync_service.dart';
import 'package:herculex/features/workouts/data/workout_heart_repository.dart';
import 'package:herculex/features/workouts/data/workouts_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/test_database.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;
  late WorkoutsRepository repo;
  late ProviderContainer container;
  late WearWorkoutSyncService service;
  late Map<String, dynamic> fixture;

  setUp(() async {
    WearSyncService.resetForTesting();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel(WearSyncService.channelName),
          (_) async => null,
        );
    SharedPreferences.setMockInitialValues({});
    db = await openTestDatabase();
    repo = WorkoutsRepository(db, const SystemClock());
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        sharedPreferencesProvider.overrideWithValue(
          await SharedPreferences.getInstance(),
        ),
      ],
    );
    final refProvider = Provider<Ref>((ref) => ref);
    service = WearWorkoutSyncService(
      repo,
      WearSyncService(),
      db,
      container.read(refProvider),
    );
    fixture =
        jsonDecode(File('test/fixtures/watch_sync_v2.json').readAsStringSync())
            as Map<String, dynamic>;
    final catalogId = await db
        .into(db.exerciseCatalog)
        .insert(
          ExerciseCatalogCompanion.insert(
            name: 'Watch Fixture Press',
            slug: const Value('watch-fixture-press'),
            primaryMuscle: 'Chest',
            equipment: 'barbell',
            mechanics: 'compound',
            force: 'push',
            plane: 'horizontal',
          ),
        );
    ((fixture['payload']['exercises'] as List).first['template']
            as Map)['catalogExerciseId'] =
        catalogId;
  });
  tearDown(() async {
    service.dispose();
    container.dispose();
    await db.close();
    WearSyncService.resetForTesting();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel(WearSyncService.channelName),
          null,
        );
  });

  Future<bool> deliver(
    String eventId, {
    String action = 'updated',
    int? revision,
  }) {
    if (revision != null) fixture['revision'] = revision;
    return WearSyncService.onAppleWatchWorkoutEvent!({
      'eventId': eventId,
      'action': action,
      'session_json': jsonEncode(fixture),
    });
  }

  test(
    'shared v2 fixture preserves set identity, fractional RPE and opaque metadata',
    () async {
      expect(await deliver('first'), isTrue);
      expect(await deliver('first'), isTrue);
      final sessions = await db.select(db.workoutSessions).get();
      expect(sessions.length, 1);
      expect(
        sessions.single.startedAt.millisecondsSinceEpoch,
        fixture['payload']['startedAtEpochMs'],
      );
      final sets = await db.select(db.setEntries).get();
      expect(sets.length, 1);
      expect(sets.single.weightKg, 80.5);
      expect(sets.single.rpeX10, 85);
      expect(
        jsonDecode(sets.single.setTypeMetaJson!)['unknownFutureField'],
        isTrue,
      );
      final envelope = WearSyncEnvelope.decode(
        jsonEncode(fixture),
        fallbackEntity: 'active_workout',
        fallbackEntityId: '',
        fallbackOrigin: 'watch',
      );
      expect(envelope.schemaVersion, 2);
    },
  );

  test(
    'final snapshot alone imports an offline workout and later updates cannot reopen it',
    () async {
      fixture['payload']['endedAtEpochMs'] = 1792580400000;
      expect(
        await deliver('finish', action: 'finished', revision: 101),
        isTrue,
      );
      expect(
        (await db.select(db.workoutSessions).get()).single.endedAt,
        isNotNull,
      );
      expect(await deliver('late-start', revision: 102), isTrue);
      expect(await repo.watchActiveSession().first, isNull);
      expect((await db.select(db.setEntries).get()).length, 1);
    },
  );

  test(
    'unrelated active phone workout is preserved through offline watch import',
    () async {
      final phoneId = await repo.startSession(sessionUuid: 'phone-existing');
      expect(await deliver('watch-start'), isTrue);
      expect((await repo.watchActiveSession().first)?.id, phoneId);
      expect((await db.select(db.workoutSessions).get()).length, 1);
      fixture['payload']['endedAtEpochMs'] = 1792580400000;
      expect(
        await deliver('watch-end', action: 'finished', revision: 101),
        isTrue,
      );
      expect((await repo.watchActiveSession().first)?.id, phoneId);
      expect((await db.select(db.workoutSessions).get()).length, 2);
    },
  );

  test(
    'discard tombstone prevents an older delivered start from resurrecting a workout',
    () async {
      expect(
        await deliver('discard', action: 'discarded', revision: 110),
        isTrue,
      );
      expect(await deliver('late', revision: 100), isTrue);
      expect(await db.select(db.workoutSessions).get(), isEmpty);
    },
  );

  test(
    'a workout discarded on the phone does not come back when the watch finishes it',
    () async {
      await deliver('start');
      final id = (await db.select(db.workoutSessions).get()).single.id;
      await repo.deleteSession(id);

      fixture['payload']['endedAtEpochMs'] = 1792580400000;
      expect(
        await deliver('finish', action: 'finished', revision: 101),
        isTrue,
      );
      expect(await db.select(db.workoutSessions).get(), isEmpty);
    },
  );

  test(
    'a phone workout discarded before the watch said anything stays gone',
    () async {
      final id = await repo.startSession(
        sessionUuid: fixture['entityId'] as String,
      );
      await repo.deleteSession(id);

      fixture['payload']['endedAtEpochMs'] = 1792580400000;
      expect(await deliver('finish', action: 'finished'), isTrue);
      expect(await db.select(db.workoutSessions).get(), isEmpty);
    },
  );

  test('a discarded workout keeps none of what the watch sent', () async {
    await deliver('start');
    final id = (await db.select(db.workoutSessions).get()).single.id;
    await repo.deleteSession(id);

    final kept = await db
        .customSelect('SELECT * FROM apple_watch_sessions')
        .getSingle();
    expect(kept.data['payload_json'], isNot(contains('exercises')));
    expect(kept.data['session_id'], isNull);
  });

  group('finished on the watch, discarded on the phone', () {
    late WatchDiscardQuestions questions;

    /// Starts on the watch, is discarded here, then the watch's finish arrives.
    Future<void> conflict() async {
      questions = WatchDiscardQuestions(db);
      await deliver('start');
      await repo.deleteSession(
        (await db.select(db.workoutSessions).get()).single.id,
      );
      fixture['payload']['endedAtEpochMs'] = 1792580400000;
      await deliver('finish', action: 'finished', revision: 101);
    }

    test('waits for an answer instead of coming back', () async {
      await conflict();

      expect(await db.select(db.workoutSessions).get(), isEmpty);
      final asked = await questions.watch().first;
      expect(asked.single.workoutName, 'Watch fixture');
    });

    test('keeping it brings in the watch workout, once', () async {
      await conflict();
      final asked = (await questions.watch().first).single;

      expect(await questions.keep(asked), isTrue);
      expect(await questions.keep(asked), isTrue);

      final session = (await db.select(db.workoutSessions).get()).single;
      expect(session.endedAt, isNotNull);
      expect((await db.select(db.setEntries).get()).single.weightKg, 80.5);
      expect(await questions.watch().first, isEmpty);
    });

    test('discarding it tells the watch to remove it', () async {
      final ends = <Map<Object?, Object?>>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel(WearSyncService.channelName),
            (call) async {
              if (call.method == 'endWorkoutOnWatch') {
                ends.add(call.arguments as Map<Object?, Object?>);
              }
              return null;
            },
          );
      await conflict();

      await questions.discard((await questions.watch().first).single);
      await deliver('again', action: 'finished', revision: 102);

      expect(ends.single['outcome'], 'removed');
      expect(ends.single['entity_id'], fixture['entityId']);
      expect(await questions.watch().first, isEmpty);
      expect(await db.select(db.workoutSessions).get(), isEmpty);
    });

    test('deleting a finished workout from history never asks', () async {
      questions = WatchDiscardQuestions(db);
      fixture['payload']['endedAtEpochMs'] = 1792580400000;
      await deliver('finish', action: 'finished', revision: 101);
      await repo.deleteSession(
        (await db.select(db.workoutSessions).get()).single.id,
      );

      await deliver('again', action: 'finished', revision: 102);

      expect(await questions.watch().first, isEmpty);
    });

    test('a workout discarded on the watch never asks', () async {
      questions = WatchDiscardQuestions(db);
      await deliver('start');
      await deliver('discard', action: 'discarded', revision: 101);
      await deliver('late', action: 'finished', revision: 102);

      expect(await questions.watch().first, isEmpty);
    });
  });

  test(
    'the watch is told discarded, also after the phone app restarted',
    () async {
      final ends = <Map<Object?, Object?>>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel(WearSyncService.channelName),
            (call) async {
              if (call.method == 'endWorkoutOnWatch') {
                ends.add(call.arguments as Map<Object?, Object?>);
              }
              return null;
            },
          );
      final uuid = fixture['entityId'] as String;
      // Nothing was pushed by this service, as after a restart.
      final id = await repo.startSession(sessionUuid: uuid);
      await repo.deleteSession(id);
      await service.notifySessionEnded(uuid);

      expect(ends.single['outcome'], 'discarded');
    },
  );

  test(
    'failed apply has no receipt or partial session and can be retried',
    () async {
      final exercise = fixture['payload']['exercises'][0] as Map;
      final original = exercise['sets'];
      exercise['sets'] = 'invalid';
      expect(await deliver('retry'), isFalse);
      expect(await db.select(db.workoutSessions).get(), isEmpty);
      expect(
        await db.customSelect('SELECT * FROM processed_watch_commands').get(),
        isEmpty,
      );
      exercise['sets'] = original;
      expect(await deliver('retry'), isTrue);
      expect((await db.select(db.workoutSessions).get()).length, 1);
    },
  );

  test(
    'HealthKit confirmation after workout completion updates export without reopening',
    () async {
      fixture['payload']['endedAtEpochMs'] = 1792580400000;
      await deliver('finish', action: 'finished');
      fixture['payload']['healthExport'] = {
        'owner': 'watch',
        'status': 'saved',
        'healthKitUuid': 'health-uuid',
      };
      expect(
        await deliver('health', action: 'healthSaved', revision: 101),
        isTrue,
      );
      final health = await db
          .customSelect('SELECT * FROM watch_health_exports')
          .getSingle();
      expect(health.data['healthkit_uuid'], 'health-uuid');
      expect(health.data['status'], 'saved');
      expect(await repo.watchActiveSession().first, isNull);
    },
  );

  test(
    'watch cannot take HealthKit ownership after the phone reserved export',
    () async {
      await db.customStatement(
        'INSERT INTO watch_health_exports (entity_id, owner, status) VALUES (?, ?, ?)',
        [fixture['entityId'], 'phone', 'saved'],
      );
      expect(await deliver('claim', action: 'healthClaim'), isTrue);
      final health = await db
          .customSelect('SELECT * FROM watch_health_exports')
          .getSingle();
      expect(health.data['owner'], 'phone');
    },
  );

  const heart = {
    'average': 126,
    'highest': 153,
    'samples': [
      [0, 101],
      [5, 153],
    ],
  };

  Future<bool> finish(String eventId, {int revision = 101}) {
    fixture['payload']['endedAtEpochMs'] = 1792580400000;
    fixture['payload']['activeEnergyKcal'] = 210;
    return deliver(eventId, action: 'finished', revision: revision);
  }

  test('the final message brings the heart rate of the workout', () async {
    fixture['payload']['heartRate'] = heart;
    expect(await finish('finish'), isTrue);
    final session = (await db.select(db.workoutSessions).get()).single;
    final summary = await WorkoutHeartRepository(db).watch(session.id).first;
    expect((summary!.average, summary.highest), (126, 153));
    expect(summary.samples.last, (second: 5, bpm: 153));
  });

  test(
    'heart rate still arrives when the phone finished the workout first',
    () async {
      expect(await deliver('start'), isTrue);
      final session = (await db.select(db.workoutSessions).get()).single;
      final ended = DateTime.fromMillisecondsSinceEpoch(1792579000000);
      await repo.endSession(session.id, endedAt: ended, caloriesBurned: 99);
      final setsBefore = await db.select(db.setEntries).get();
      final updates = WorkoutHeartRepository(db).watch(session.id);
      final seen = <int?>[];
      final sub = updates.listen((s) => seen.add(s?.highest));
      await pumpEventQueue();

      fixture['payload']['heartRate'] = heart;
      ((fixture['payload']['exercises'] as List).first['sets'] as List)
              .first['reps'] =
          20;
      expect(await finish('late-finish'), isTrue);
      await pumpEventQueue();
      await sub.cancel();

      expect(seen, [null, 153], reason: 'the open result refreshes itself');
      final after = (await db.select(db.workoutSessions).get()).single;
      expect(after.endedAt, ended);
      expect(after.caloriesBurned, 99);
      expect(await db.select(db.setEntries).get(), setsBefore);
    },
  );

  test('heart rate stays out of every synced table', () async {
    fixture['payload']['heartRate'] = heart;
    expect(await finish('finish'), isTrue);
    final tables = await db
        .customSelect("SELECT name FROM sqlite_master WHERE type = 'table'")
        .get();
    for (final table in tables) {
      final name = table.data['name'] as String;
      if (name == 'apple_watch_sessions') continue;
      for (final row in await db.customSelect('SELECT * FROM "$name"').get()) {
        final text = row.data.toString();
        expect(text, isNot(contains('"highest"')), reason: name);
        expect(text, isNot(contains('heartRate')), reason: name);
      }
    }
  });

  Future<int> routine() async {
    final templates = TemplatesRepository(db);
    final catalogId =
        ((fixture['payload']['exercises'] as List).first['template']
                as Map)['catalogExerciseId']
            as int;
    final id = (await templates.createTemplate(name: 'Push A')).id;
    await templates.addExerciseToTemplate(
      templateId: id,
      exerciseId: catalogId,
      targetSets: 1,
      targetWeightKg: 80,
    );
    return id;
  }

  void keepOneExtraSet(int templateId) {
    final template =
        (fixture['payload']['exercises'] as List).first['template'] as Map;
    fixture['payload']['keepInRoutine'] = true;
    fixture['payload']['routineId'] = templateId;
    fixture['payload']['routineEdits'] = {
      'extraSets': [
        {'exercise': template, 'count': 1},
      ],
    };
  }

  test('keep in routine applies once, however often it arrives', () async {
    final templateId = await routine();
    keepOneExtraSet(templateId);
    expect(await finish('finish'), isTrue);
    expect(await finish('finish'), isTrue);
    expect(await finish('finish-again', revision: 102), isTrue);
    expect(await db.select(db.templateSets).get(), hasLength(2));
  });

  test('a deleted routine does not stop the workout being saved', () async {
    final templateId = await routine();
    await TemplatesRepository(db).deleteTemplate(templateId);
    keepOneExtraSet(templateId);
    expect(await finish('finish'), isTrue);
    expect(
      (await db.select(db.workoutSessions).get()).single.endedAt,
      isNotNull,
    );
  });

  test('tools are attached and notes added to the workout once', () async {
    final set =
        ((fixture['payload']['exercises'] as List).first['sets'] as List).first
            as Map;
    set['tools'] = ['belt', 'straps'];
    fixture['payload']['notes'] = ['Watch Fixture Press, set 1: Felt heavy'];
    expect(await finish('finish'), isTrue);
    expect(await finish('finish-again', revision: 102), isTrue);

    final attached = await db.select(db.setAccessories).get();
    final kinds = {
      for (final a in await db.select(db.accessories).get()) a.id: a.kind,
    };
    expect(
      {for (final a in attached) kinds[a.accessoryId]},
      {'belt', 'straps'},
    );
    final session = (await db.select(db.workoutSessions).get()).single;
    expect(session.notes, 'Watch Fixture Press, set 1: Felt heavy');
  });

  test('a rest time changed on the watch is kept', () async {
    (fixture['payload']['exercises'] as List).first['restSeconds'] = 150;
    expect(await deliver('start'), isTrue);
    final row = (await db.select(db.workoutExercises).get()).single;
    expect(row.targetRestSeconds, 150);
  });

  Map<String, dynamic> watchSet() =>
      ((fixture['payload']['exercises'] as List).first['sets'] as List).first
          as Map<String, dynamic>;

  Future<List<String>> reportEvents() async => [
    for (final e in await db.select(db.workoutReportEvents).get()) e.kind,
  ];

  test(
    'repeated messages keep the watch rows and count no changes of their own',
    () async {
      expect(await deliver('start'), isTrue);
      final first = (await db.select(db.setEntries).get()).single.id;
      expect(await deliver('again', revision: 101), isTrue);
      expect(await deliver('and-again', revision: 102), isTrue);

      expect((await db.select(db.setEntries).get()).single.id, first);
      expect(await db.select(db.workoutExercises).get(), hasLength(1));
      expect(await reportEvents(), isEmpty);
    },
  );

  test(
    'editing details on the watch leaves a tick made on the phone',
    () async {
      watchSet()
        ..['completed'] = false
        ..remove('completedAtEpochMs');
      expect(await deliver('start'), isTrue);
      final id = (await db.select(db.setEntries).get()).single.id;
      await repo.updateSet(setId: id, isCompleted: true);
      final session = (await db.select(db.workoutSessions).get()).single;
      await service.pushActiveSessionToWatch(session);

      // The watch had not heard of the tick when its details were edited.
      watchSet()['setTypeMetaJson'] = '{"miniSets":[4]}';
      (watchSet()['syncVersions'] as Map)['details'] = {
        'revision': 9000000000000000,
        'origin': 'watch',
      };
      expect(await deliver('details', revision: 9000000000000000), isTrue);

      final set = (await db.select(db.setEntries).get()).single;
      expect(set.isCompleted, isTrue);
      expect(set.setTypeMetaJson, '{"miniSets":[4]}');
    },
  );

  test('a set the watch never touched keeps the phone tick', () async {
    watchSet()
      ..['completed'] = false
      ..remove('completedAtEpochMs')
      ..remove('syncVersions');
    expect(await deliver('start'), isTrue);
    final id = (await db.select(db.setEntries).get()).single.id;
    await repo.updateSet(setId: id, isCompleted: true);
    await service.pushActiveSessionToWatch(
      (await db.select(db.workoutSessions).get()).single,
    );

    expect(await deliver('later', revision: 9000000000000000), isTrue);

    expect((await db.select(db.setEntries).get()).single.isCompleted, isTrue);
  });
}
