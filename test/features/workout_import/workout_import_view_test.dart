import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/features/workout_import/domain/import_log_entry.dart';
import 'package:herculex/features/workout_import/domain/imported_workout.dart';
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

void main() {
  testWidgets('offers the Hevy file picker and an empty logbook', (
    tester,
  ) async {
    await _pump(tester, const []);
    expect(find.text('Choose Hevy CSV file'), findsOneWidget);
    expect(find.text('No imports yet.'), findsOneWidget);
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
}
