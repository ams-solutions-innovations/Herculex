import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/workouts/application/workout_options_providers.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/features/workouts/domain/workout_sound.dart';
import 'package:herculex/features/workouts/presentation/dialogs/full_screen_rpe_picker.dart';
import 'package:herculex/features/workouts/presentation/views/dynamic_workout_view.dart';
import 'package:herculex/services/platform/workout_sound_player.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/test_database.dart';

class _RecordingPlayer implements WorkoutSoundPlayer {
  final played = <WorkoutSound>[];

  @override
  Future<void> play(WorkoutSound sound, {required double volume}) async {
    played.add(sound);
  }
}

/// The full-screen workout obeys Settings → Workouts: the effort prompt after
/// a set, the hop to a superset partner, and the tick on completing a set.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late SharedPreferences prefs;
  late _RecordingPlayer player;
  late ProviderContainer container;
  late WorkoutSessionData session;
  late int secondWe;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    db = await openTestDatabase();
    player = _RecordingPlayer();

    Future<int> exercise(String name) => db
        .into(db.exerciseCatalog)
        .insert(
          ExerciseCatalogCompanion.insert(
            name: name,
            primaryMuscle: 'Chest',
            equipment: 'barbell',
            mechanics: 'compound',
            force: 'push',
            plane: 'sagittal',
          ),
        );
    final alpha = await exercise('Alpha Press');
    final beta = await exercise('Beta Row');
    final sessionId = await db
        .into(db.workoutSessions)
        .insert(WorkoutSessionsCompanion.insert(startedAt: DateTime(2026, 12)));
    Future<int> slot(int exerciseId, int order) => db
        .into(db.workoutExercises)
        .insert(
          WorkoutExercisesCompanion.insert(
            sessionId: sessionId,
            exerciseId: exerciseId,
            orderIndex: order,
            supersetGroup: const Value(1),
          ),
        );
    await slot(alpha, 0);
    secondWe = await slot(beta, 1);
    final slots = await db.select(db.workoutExercises).get();
    for (final we in slots.map((e) => e.id)) {
      for (var i = 0; i < 2; i++) {
        await db
            .into(db.setEntries)
            .insert(
              SetEntriesCompanion.insert(
                workoutExerciseId: we,
                setIndex: i,
                weightKg: 50,
                reps: 8,
              ),
            );
      }
    }
    session = await (db.select(
      db.workoutSessions,
    )..where((s) => s.id.equals(sessionId))).getSingle();
  });

  tearDown(() => db.close());

  /// The full-screen workout runs looping animations, so pumpAndSettle never
  /// settles; pump a bounded number of frames and give the database real time.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> pumpView(WidgetTester tester) async {
    container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        appDatabaseProvider.overrideWithValue(db),
        workoutSoundPlayerProvider.overrideWithValue(player),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(home: DynamicWorkoutView(session: session)),
      ),
    );
    await settle(tester);
  }

  Future<void> completeFirstSet(WidgetTester tester) async {
    await tester.tap(find.text('Complete set'));
    await settle(tester);
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  }

  Future<int> completedSets() async => (await (db.select(
    db.setEntries,
  )..where((t) => t.isCompleted.equals(true))).get()).length;

  group('superset auto-scroll', () {
    testWidgets('on: completing a set hops to the superset partner', (
      tester,
    ) async {
      await pumpView(tester);

      await completeFirstSet(tester);

      expect(await tester.runAsync(completedSets), 1);
      expect(container.read(activeWorkoutFocusedExerciseIdProvider), secondWe);
      await unmount(tester);
    });

    testWidgets('off: completing a set stays on the same exercise', (
      tester,
    ) async {
      await prefs.setBool(supersetAutoScrollPrefsKey, false);
      await pumpView(tester);

      await completeFirstSet(tester);

      // The set was logged, and the view did not move on to the partner.
      expect(await tester.runAsync(completedSets), 1);
      expect(
        container.read(activeWorkoutFocusedExerciseIdProvider),
        isNot(secondWe),
      );
      await unmount(tester);
    });
  });

  group('RPE prompt', () {
    testWidgets('on: completing a set asks for the effort', (tester) async {
      await pumpView(tester);

      await completeFirstSet(tester);

      expect(find.byType(FullScreenRpePicker), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('off: completing a set does not ask', (tester) async {
      await prefs.setBool(rpeEnabledPrefsKey, false);
      await pumpView(tester);

      await completeFirstSet(tester);

      expect(find.byType(FullScreenRpePicker), findsNothing);
      await unmount(tester);
    });
  });

  group('check-set sound', () {
    testWidgets('on: completing a set ticks once', (tester) async {
      await prefs.setBool(checkSetSoundPrefsKey, true);
      await pumpView(tester);

      await completeFirstSet(tester);

      expect(player.played, [WorkoutSound.setCheck]);
      await unmount(tester);
    });

    testWidgets('off by default: completing a set is silent', (tester) async {
      await pumpView(tester);

      await completeFirstSet(tester);

      expect(player.played, isEmpty);
      await unmount(tester);
    });
  });
}
