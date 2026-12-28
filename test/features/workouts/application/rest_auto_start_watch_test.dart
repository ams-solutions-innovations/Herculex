import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/nutrition/data/wear_sync_contract.dart';
import 'package:herculex/features/nutrition/data/wear_sync_service.dart';
import 'package:herculex/features/watch/domain/watch_layout.dart';
import 'package:herculex/features/workouts/application/rest_timer_auto_start.dart';
import 'package:herculex/features/workouts/application/rest_timer_controller.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/features/workouts/data/workouts_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../../../support/test_database.dart';

/// "Rest starts by itself" on the watch decides for the sets the watch ticked
/// off. Sets ticked on the phone rest as the phone is set.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(WearSyncService.channelName);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late AppDatabase db;
  late WorkoutsRepository repo;
  late ProviderContainer container;
  late int exercise;
  late int exerciseRow;
  late int firstSet;
  late int secondSet;
  late String sessionUuid;

  setUpAll(() {
    // The phone's own rest alert is scheduled in local time.
    tzdata.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('UTC'));
  });

  Future<void> open({required bool autoRest}) async {
    WearSyncService.resetForTesting();
    messenger.setMockMethodCallHandler(channel, (call) async => null);
    SharedPreferences.setMockInitialValues({
      'watch_layout': jsonEncode(
        WatchLayout.standard
            .copyWith(
              updatedAtEpochMs: 1,
              switches: WatchSwitches(autoRest: autoRest),
            )
            .toJson(),
      ),
    });
    final prefs = await SharedPreferences.getInstance();
    db = await openTestDatabase();
    repo = WorkoutsRepository(db, const SystemClock());
    container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        appDatabaseProvider.overrideWithValue(db),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await db.close();
      messenger.setMockMethodCallHandler(channel, null);
      WearSyncService.resetForTesting();
    });
    // As the app does at start: the sync service hears the watch.
    container.read(wearWorkoutSyncServiceProvider);

    exercise = await db
        .into(db.exerciseCatalog)
        .insert(
          ExerciseCatalogCompanion.insert(
            name: 'Rest Press',
            primaryMuscle: 'Chest',
            equipment: 'Dumbbell',
            mechanics: 'compound',
            force: 'push',
            plane: 'horizontal',
          ),
        );
    final session = await repo.startSession(sessionUuid: 'rest-session');
    sessionUuid = 'rest-session';
    exerciseRow = await repo.addExerciseToSession(
      sessionId: session,
      exerciseId: exercise,
    );
    firstSet = await repo.addSet(
      workoutExerciseId: exerciseRow,
      weightKg: 40,
      reps: 8,
    );
    secondSet = await repo.addSet(
      workoutExerciseId: exerciseRow,
      weightKg: 40,
      reps: 8,
    );
    container.listen(restTimerAutoStartProvider, (_, _) {});
    await pumpEventQueue(times: 100);
  }

  /// The watch's copy of the workout: which of its sets are done.
  Future<void> fromWatch(List<({int? id, bool done})> sets) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final envelope = WearSyncEnvelope.wrap(
      entity: wearSyncEntityActiveWorkout,
      entityId: sessionUuid,
      revision: 1,
      origin: wearSyncOriginWatch,
      updatedAtEpochMs: now + 1000,
      payload: {
        'currentExerciseIndex': 0,
        'currentSetIndex': 0,
        'exercises': [
          {
            'wireId': 'exercise_$exerciseRow',
            'template': {'catalogExerciseId': exercise, 'name': 'Rest Press'},
            'sets': [
              for (final set in sets)
                {
                  if (set.id != null) 'wireId': 'set_${set.id}',
                  'weight': 40,
                  'reps': 8,
                  'completed': set.done,
                  if (set.done) 'completedAtEpochMs': now,
                },
            ],
          },
        ],
      },
    ).encode();
    await messenger.handlePlatformMessage(
      WearSyncService.channelName,
      const StandardMethodCodec().encodeMethodCall(
        MethodCall('onWatchWorkoutUpdated', {'session_json': envelope}),
      ),
      (_) {},
    );
    await pumpEventQueue(times: 100);
  }

  Future<int> done() async =>
      (await repo.watchSetsForWorkoutExercise(exerciseRow).first)
          .where((s) => s.isCompleted)
          .length;

  bool resting() => container.read(restTimerProvider).isRunning;

  test('a set ticked on the watch starts no rest when switched off', () async {
    await open(autoRest: false);

    await fromWatch([(id: firstSet, done: true), (id: secondSet, done: false)]);

    expect(await done(), 1);
    expect(resting(), isFalse);
  });

  test('nor does a set the watch added already done', () async {
    await open(autoRest: false);

    await fromWatch([
      (id: firstSet, done: false),
      (id: secondSet, done: false),
      (id: null, done: true),
    ]);

    expect(await done(), 1);
    expect(resting(), isFalse);
  });

  test('the same set rests while the switch is on', () async {
    await open(autoRest: true);

    await fromWatch([(id: firstSet, done: true), (id: secondSet, done: false)]);

    expect(await done(), 1);
    expect(resting(), isTrue);
  });

  test('a set ticked on the phone rests whatever the watch says', () async {
    await open(autoRest: false);
    await fromWatch([(id: firstSet, done: true), (id: secondSet, done: false)]);

    await repo.updateSet(setId: secondSet, isCompleted: true);
    await pumpEventQueue(times: 100);

    expect(await done(), 2);
    expect(resting(), isTrue);
  });
}
