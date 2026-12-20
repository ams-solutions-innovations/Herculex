import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/features/workout_import/application/workout_import_providers.dart';
import 'package:herculex/features/workout_import/domain/import_log_entry.dart';
import 'package:herculex/features/workout_import/domain/imported_workout.dart';
import 'package:herculex/features/workout_import/domain/replace_review.dart';
import 'package:herculex/features/workout_import/presentation/workout_import_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

ImportLogEntry _entry(String id, {DateTime? undoneAt}) => ImportLogEntry(
  id: id,
  source: ImportSource.hevy,
  importedAt: DateTime(2026, 12, 2, 19, 10),
  workouts: 139,
  sets: 3311,
  skipped: 2,
  createdExercises: const ['supine press'],
  sessionUuids: const ['a', 'b'],
  undoneAt: undoneAt,
);

Future<void> _pump(WidgetTester tester, List<ImportLogEntry> log) async {
  SharedPreferences.setMockInitialValues({
    if (log.isNotEmpty)
      'workout_import_log_v1': jsonEncode([for (final e in log) e.toJson()]),
  });
  final prefs = await SharedPreferences.getInstance();
  final router = GoRouter(
    routes: [GoRoute(path: '/', builder: (_, _) => const WorkoutImportView())],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
}

/// A controller that is already holding a read file, and records the call
/// that would write it.
class _ReadyController extends WorkoutImportController {
  _ReadyController(this.pairs);

  final List<ReplacePair> pairs;
  final confirmed = <Map<int, ReplaceChoice>>[];

  @override
  WorkoutImportState build() {
    final workout = ImportedWorkout(
      title: 'Push',
      startedAt: DateTime(2026, 11, 2, 18, 32),
      endedAt: DateTime(2026, 11, 2, 19, 24),
      exercises: const [
        ImportedExercise(title: 'Bench Press', sets: [ImportedSet(reps: 5)]),
      ],
    );
    return ImportReady(
      ImportSource.hevy,
      [workout],
      ImportPreview(
        newWorkouts: 1,
        newSets: 1,
        alreadyImported: 0,
        overlapping: 0,
        fresh: [workout],
        replacePairs: pairs,
      ),
    );
  }

  @override
  Future<void> confirm({Map<int, ReplaceChoice> choices = const {}}) async {
    confirmed.add(choices);
  }
}

ReplacePair _pairFor(int id) => ReplacePair(
  summary: HealthSummary(
    sessionId: id,
    title: 'Strength training',
    startedAt: DateTime(2026, 11, 2, 18, 32),
    endedAt: DateTime(2026, 11, 2, 19, 20),
    caloriesKcal: 300,
  ),
  replacement: ImportedWorkout(
    title: 'Push',
    startedAt: DateTime(2026, 11, 2, 18, 32),
    endedAt: DateTime(2026, 11, 2, 19, 24),
    exercises: const [],
  ),
);

Future<_ReadyController> _pumpReady(
  WidgetTester tester,
  List<ReplacePair> pairs,
) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final controller = _ReadyController(pairs);
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        workoutImportControllerProvider.overrideWith(() => controller),
      ],
      child: MaterialApp.router(
        routerConfig: GoRouter(
          routes: [
            GoRoute(path: '/', builder: (_, _) => const WorkoutImportView()),
          ],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return controller;
}

void main() {
  group('replace review', () {
    testWidgets('an import that replaces summaries asks first', (tester) async {
      final controller = await _pumpReady(tester, [_pairFor(7)]);

      expect(find.textContaining('1 health summary'), findsOneWidget);
      await tester.tap(find.text('Import 1 workouts'));
      await tester.pumpAndSettle();

      expect(find.text('Finish review'), findsOneWidget);
      expect(controller.confirmed, isEmpty, reason: 'nothing written yet');
    });

    testWidgets('closing the review writes nothing', (tester) async {
      final controller = await _pumpReady(tester, [_pairFor(7)]);
      await tester.tap(find.text('Import 1 workouts'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();

      expect(controller.confirmed, isEmpty);
      expect(find.text('Import 1 workouts'), findsOneWidget);
    });

    testWidgets('finishing imports with the choices made', (tester) async {
      final controller = await _pumpReady(tester, [_pairFor(7)]);
      await tester.tap(find.text('Import 1 workouts'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Finish review'));
      await tester.pumpAndSettle();

      expect(controller.confirmed, [
        {7: ReplaceChoice.skip},
      ]);
    });

    testWidgets('with nothing to replace there is nothing to review', (
      tester,
    ) async {
      final controller = await _pumpReady(tester, const []);

      await tester.tap(find.text('Import 1 workouts'));
      await tester.pumpAndSettle();

      expect(find.text('Finish review'), findsNothing);
      expect(controller.confirmed, [const <int, ReplaceChoice>{}]);
    });
  });

  testWidgets('offers the Hevy file picker and an empty logbook', (
    tester,
  ) async {
    await _pump(tester, const []);
    expect(find.text('Choose Hevy CSV file'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('No imports yet.'), 200);
  });

  testWidgets('the logbook lists each import with Undo until undone', (
    tester,
  ) async {
    await _pump(tester, [
      _entry('one'),
      _entry('two', undoneAt: DateTime(2026, 12, 3)),
    ]);
    await tester.scrollUntilVisible(find.text('Import history'), 200);
    expect(find.textContaining('139 workouts · 3311 sets'), findsNWidgets(2));
    expect(find.textContaining('undone'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
  });

  testWidgets('also offers the phone health store', (tester) async {
    await _pump(tester, const []);
    await tester.scrollUntilVisible(find.text('From Health Connect'), 200);
    expect(find.text('Continue'), findsOneWidget);
  });

  testWidgets('a health import is listed without a set count', (tester) async {
    await _pump(tester, [
      ImportLogEntry(
        id: 'h',
        source: ImportSource.appleHealth,
        importedAt: DateTime(2026, 12, 7, 12),
        workouts: 3,
        sets: 0,
        skipped: 0,
        createdExercises: const [],
        sessionUuids: const ['x'],
      ),
    ]);
    await tester.scrollUntilVisible(find.text('Import history'), 200);
    expect(find.textContaining('Apple Health'), findsWidgets);
    expect(find.textContaining('3 workouts'), findsOneWidget);
    expect(find.textContaining('0 sets'), findsNothing);
  });
}
