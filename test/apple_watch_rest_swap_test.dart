import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/nutrition/data/wear_sync_service.dart';
import 'package:herculex/features/workouts/application/rest_timer_controller.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/features/workouts/data/wear_workout_sync_service.dart';
import 'package:herculex/features/workouts/data/workouts_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/test_database.dart';

/// Rest and swaps between the phone and the Apple Watch.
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
        // The app has one sync service; the rest timer asks it.
        wearWorkoutSyncServiceProvider.overrideWith((ref) => service),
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
    'a rest changed or skipped on the watch moves the phone timer',
    () async {
      await deliver('first');
      final timer = container.read(restTimerProvider.notifier);
      final now = DateTime.now();
      Future<void> rest(String id, int revision, DateTime? ends, DateTime at) {
        fixture['payload']['rest'] = {
          'endsAtEpochMs': ends?.millisecondsSinceEpoch ?? 0,
          'totalSeconds': 105,
          'changedAtEpochMs': at.millisecondsSinceEpoch,
        };
        return deliver(id, revision: revision);
      }

      final ends = now.add(const Duration(seconds: 60));
      await rest('plus', 200, ends, now);
      expect(
        container.read(restTimerProvider).endsAt!.millisecondsSinceEpoch,
        ends.millisecondsSinceEpoch,
      );
      expect(container.read(restTimerProvider).targetSeconds, 105);

      // The set that began this rest reaches the timer late.
      timer.start(
        seconds: 90,
        startedAt: now.subtract(const Duration(seconds: 30)),
      );
      expect(container.read(restTimerProvider).targetSeconds, 105);

      await rest('skip', 201, null, now.add(const Duration(seconds: 1)));
      expect(container.read(restTimerProvider).isRunning, isFalse);

      // The same rest, still carried along by an older message.
      await rest('old', 202, ends, now);
      expect(container.read(restTimerProvider).isRunning, isFalse);
    },
  );

  test('the watch hears which exercises were swapped', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final pushed = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel(WearSyncService.channelName),
          (call) async {
            if (call.method == 'syncActiveSession') {
              pushed.add((call.arguments as Map)['session_json'] as String);
            }
            return null;
          },
        );
    Future<int> lift(String name) => db
        .into(db.exerciseCatalog)
        .insert(
          ExerciseCatalogCompanion.insert(
            name: name,
            primaryMuscle: 'Chest',
            equipment: 'machine',
            mechanics: 'isolation',
            force: 'push',
            plane: 'horizontal',
          ),
        );
    final from = await lift('Swap From');
    final to = await lift('Swap To');
    final sessionId = await repo.startSession(sessionUuid: 'swap-session');
    final row = await repo.addExerciseToSession(
      sessionId: sessionId,
      exerciseId: from,
    );
    await repo.substituteExercise(workoutExerciseId: row, newExerciseId: to);

    await service.pushActiveSessionToWatch(
      (await repo.watchActiveSession().first)!,
    );

    final swaps =
        (jsonDecode(pushed.last) as Map)['payload']['swaps'] as List<dynamic>;
    expect(swaps.single['from']['catalogExerciseId'], from);
    expect(swaps.single['to']['name'], 'Swap To');
  });
}
