import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/workouts/data/workouts_repository.dart';
import 'package:herculex/features/workouts/presentation/views/workout_history_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_clock.dart';
import '../support/test_database.dart';

const _pill = 'Save as template';

void main() {
  late AppDatabase db;
  final clock = FakeClock(DateTime(2026, 12, 7, 18));

  setUp(() async => db = await openTestDatabase());
  tearDown(() => db.close());

  Future<int> loggedWorkout({String? notes}) async {
    final repo = WorkoutsRepository(db, clock);
    final id = await repo.startSession(notes: notes);
    final exerciseId = await repo.addExerciseToSession(
      sessionId: id,
      exerciseId: 1,
    );
    for (var i = 0; i < 3; i++) {
      await repo.addSet(
        workoutExerciseId: exerciseId,
        weightKg: 60,
        reps: 8,
        isCompleted: true,
      );
    }
    await repo.endSession(id, endedAt: DateTime(2026, 12, 7, 19));
    return id;
  }

  Future<void> open(
    WidgetTester tester,
    int sessionId,
    Future<void> Function() check,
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
        child: MaterialApp(home: WorkoutHistoryView(sessionId: sessionId)),
      ),
    );
    try {
      await tester.pumpAndSettle();
      await check();
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    }
  }

  testWidgets('saves a past workout as a template with a prefilled name', (
    tester,
  ) async {
    final id = await loggedWorkout(notes: 'Push day');

    await open(tester, id, () async {
      await tester.tap(find.text(_pill));
      await tester.pumpAndSettle();

      final field = find.byType(TextField);
      expect(field, findsOneWidget);
      expect(
        tester.widget<TextField>(field).controller!.text,
        isNotEmpty,
        reason: 'the name is prefilled from the workout',
      );

      await tester.enterText(field, 'My push');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      final templates = await db.select(db.workoutTemplates).get();
      expect(templates.map((t) => t.name), ['My push']);
      final exercises = await db.select(db.templateExercises).get();
      expect(exercises, hasLength(1));
      expect(exercises.single.targetSets, 3);
      expect(await db.select(db.templateSets).get(), hasLength(3));
    });
  });

  testWidgets('cancelling the name dialog saves nothing', (tester) async {
    final id = await loggedWorkout();

    await open(tester, id, () async {
      await tester.tap(find.text(_pill));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(await db.select(db.workoutTemplates).get(), isEmpty);
    });
  });

  testWidgets('an empty name cannot be saved', (tester) async {
    final id = await loggedWorkout();

    await open(tester, id, () async {
      await tester.tap(find.text(_pill));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '   ');
      await tester.pump();

      final save = tester.widget<TextButton>(
        find.widgetWithText(TextButton, 'Save'),
      );
      expect(save.onPressed, isNull);
    });
  });
}
