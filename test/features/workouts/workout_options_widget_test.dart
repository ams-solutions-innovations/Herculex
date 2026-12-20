import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/workouts/application/workout_options_providers.dart';
import 'package:herculex/features/workouts/application/workout_target_providers.dart';
import 'package:herculex/features/workouts/domain/workout_sound.dart';
import 'package:herculex/features/workouts/domain/workout_target_resolver.dart';
import 'package:herculex/features/workouts/presentation/widgets/active_exercise_card.dart';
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

/// The classic workout's set row obeys Settings → Workouts: the RPE column
/// can be hidden, and checking a set can tick.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late SharedPreferences prefs;
  late _RecordingPlayer player;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    db = await openTestDatabase();
    player = _RecordingPlayer();
  });

  tearDown(() => db.close());

  Future<(WorkoutExerciseData, ExerciseCatalogData)> seed() async {
    final exerciseId = await db
        .into(db.exerciseCatalog)
        .insert(
          ExerciseCatalogCompanion.insert(
            name: 'Test Back Squat',
            primaryMuscle: 'Quads',
            equipment: 'barbell',
            mechanics: 'compound',
            force: 'push',
            plane: 'sagittal',
          ),
        );
    final sessionId = await db
        .into(db.workoutSessions)
        .insert(WorkoutSessionsCompanion.insert(startedAt: DateTime(2026, 12)));
    final weId = await db
        .into(db.workoutExercises)
        .insert(
          WorkoutExercisesCompanion.insert(
            sessionId: sessionId,
            exerciseId: exerciseId,
            orderIndex: 0,
          ),
        );
    await db
        .into(db.setEntries)
        .insert(
          SetEntriesCompanion.insert(
            workoutExerciseId: weId,
            setIndex: 0,
            weightKg: 100,
            reps: 5,
            plannedRpeX10: const Value(80),
          ),
        );
    final we = await (db.select(
      db.workoutExercises,
    )..where((t) => t.id.equals(weId))).getSingle();
    final ex = await (db.select(
      db.exerciseCatalog,
    )..where((t) => t.id.equals(exerciseId))).getSingle();
    return (we, ex);
  }

  Future<void> pumpCard(
    WidgetTester tester,
    WorkoutExerciseData we,
    ExerciseCatalogData ex,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          appDatabaseProvider.overrideWithValue(db),
          workoutSoundPlayerProvider.overrideWithValue(player),
          workoutTargetsProvider(
            we.id,
          ).overrideWith((ref) => Stream.value(const <int, WorkoutTarget>{})),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ActiveExerciseCard(
                workoutExercise: we,
                exercise: ex,
                onRemove: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  }

  group('RPE toggle', () {
    testWidgets('RPE is shown by default', (tester) async {
      final (we, ex) = await seed();
      await pumpCard(tester, we, ex);

      expect(find.text('RPE'), findsWidgets);
      await unmount(tester);
    });

    testWidgets('switched off, the column header and the cell are gone', (
      tester,
    ) async {
      await prefs.setBool(rpeEnabledPrefsKey, false);
      final (we, ex) = await seed();
      await pumpCard(tester, we, ex);

      expect(find.text('RPE'), findsNothing);
      // The planned effort shown on the cell is hidden with it.
      expect(find.textContaining('RPE'), findsNothing);
      // Weight and reps are still there.
      expect(find.text('KG'), findsOneWidget);
      expect(find.text('REPS'), findsOneWidget);
      await unmount(tester);
    });
  });

  group('check-set sound', () {
    testWidgets('checking a set ticks when the sound is on', (tester) async {
      await prefs.setBool(checkSetSoundPrefsKey, true);
      final (we, ex) = await seed();
      await pumpCard(tester, we, ex);

      await tester.tap(find.byIcon(Icons.check));
      await tester.pumpAndSettle();

      expect(player.played, [WorkoutSound.setCheck]);
      await unmount(tester);
    });

    testWidgets('checking a set is silent by default', (tester) async {
      final (we, ex) = await seed();
      await pumpCard(tester, we, ex);

      await tester.tap(find.byIcon(Icons.check));
      await tester.pumpAndSettle();

      expect(player.played, isEmpty);
      await unmount(tester);
    });

    testWidgets('unchecking a set does not tick', (tester) async {
      await prefs.setBool(checkSetSoundPrefsKey, true);
      final (we, ex) = await seed();
      await pumpCard(tester, we, ex);

      await tester.tap(find.byIcon(Icons.check)); // check
      await tester.pumpAndSettle();
      player.played.clear();
      await tester.tap(find.byIcon(Icons.check)); // uncheck
      await tester.pumpAndSettle();

      expect(player.played, isEmpty);
      await unmount(tester);
    });
  });
}
