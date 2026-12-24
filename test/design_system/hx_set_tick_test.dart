import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/components/hx_plate_bar.dart';
import 'package:herculex/design_system/components/hx_set_tick.dart';
import 'package:herculex/design_system/motion/hx_motion_scope.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/workouts/application/workout_target_providers.dart';
import 'package:herculex/features/workouts/domain/workout_target_resolver.dart';
import 'package:herculex/features/workouts/presentation/widgets/active_exercise_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/test_database.dart';

ThemeData _theme(HxDesign design) =>
    AppTheme.buildTheme(Brightness.light, AppColorTheme.classicBlue, design);

Future<void> _pump(WidgetTester tester, Widget child, {bool calm = false}) =>
    tester.pumpWidget(
      MaterialApp(
        theme: _theme(HxDesign.sage),
        builder: (context, app) => HxMotionScope(calm: calm, child: app!),
        home: Scaffold(body: Center(child: child)),
      ),
    );

double _drawn(WidgetTester tester) =>
    (tester
                .widget<CustomPaint>(
                  find.byKey(const ValueKey('hx-set-tick-check')),
                )
                .painter!
            as HxCheckPainter)
        .progress;

final _plates = find.byWidgetPredicate((w) {
  final key = w.key;
  return key is ValueKey<String> && key.value.startsWith('hx-plate-');
});

void main() {
  testWidgets('the check is drawn within 300 ms', (tester) async {
    await _pump(tester, const HxSetTick(done: false, size: 28));
    await _pump(tester, const HxSetTick(done: true, size: 28));
    await tester.pump();
    expect(_drawn(tester), 0);
    await tester.pump(const Duration(milliseconds: 120));
    expect(_drawn(tester), inExclusiveRange(0, 1));
    await tester.pump(const Duration(milliseconds: 180));
    expect(_drawn(tester), 1);
  });

  testWidgets('a set already done, or reduced motion, is simply drawn', (
    tester,
  ) async {
    await _pump(tester, const HxSetTick(done: true, size: 28));
    expect(_drawn(tester), 1);

    await _pump(tester, const HxSetTick(done: false, size: 28), calm: true);
    await _pump(tester, const HxSetTick(done: true, size: 28), calm: true);
    await tester.pump();
    expect(_drawn(tester), 1);
  });

  testWidgets('each finished set adds one pair of plates; unticking removes '
      'it', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, const HxPlateBar(done: 1, total: 4));
    expect(_plates, findsNWidgets(2));
    await _pump(tester, const HxPlateBar(done: 3, total: 4));
    await tester.pumpAndSettle();
    expect(_plates, findsNWidgets(6));
    expect(find.bySemanticsLabel('3 of 4 sets done'), findsOneWidget);
    await _pump(tester, const HxPlateBar(done: 2, total: 4));
    await tester.pumpAndSettle();
    expect(_plates, findsNWidgets(4));
    semantics.dispose();
  });

  testWidgets('a new pair slides in from both ends', (tester) async {
    await _pump(tester, const HxPlateBar(done: 0, total: 4));
    await _pump(tester, const HxPlateBar(done: 1, total: 4));
    await tester.pump();
    final left = find.byKey(const ValueKey('hx-plate-left-0'));
    final right = find.byKey(const ValueKey('hx-plate-right-0'));
    final from = (tester.getCenter(left).dx, tester.getCenter(right).dx);
    await tester.pumpAndSettle();
    expect(tester.getCenter(left).dx, closeTo(from.$1 + 40, 1));
    expect(tester.getCenter(right).dx, closeTo(from.$2 - 40, 1));
  });

  testWidgets(
    'reopening a half-done workout shows its plates without sliding',
    (tester) async {
      await _pump(tester, const HxPlateBar(done: 2, total: 4));
      final left = find.byKey(const ValueKey('hx-plate-left-1'));
      final at = tester.getCenter(left);
      await tester.pumpAndSettle();
      expect(tester.getCenter(left), at);
    },
  );

  testWidgets('10 sets fit on a 320 px wide phone', (tester) async {
    tester.view.physicalSize = const Size(960, 1920);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await _pump(tester, const HxPlateBar(done: 10, total: 10));
    expect(tester.takeException(), isNull);
    expect(_plates, findsNWidgets(20));
    for (final plate in _plates.evaluate()) {
      final rect = tester.getRect(find.byKey(plate.widget.key!));
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(320));
      expect(rect.width, greaterThanOrEqualTo(3));
    }
  });

  group('on the set row', () {
    late AppDatabase db;

    setUp(() async {
      db = await openTestDatabase();
    });
    tearDown(() => db.close());

    testWidgets('the set is saved on tap, before the tick is drawn', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final exerciseId = await db
          .into(db.exerciseCatalog)
          .insert(
            ExerciseCatalogCompanion.insert(
              name: 'Test Press',
              primaryMuscle: 'Chest',
              equipment: 'barbell',
              mechanics: 'compound',
              force: 'push',
              plane: 'horizontal',
              loggingMetric: const Value('weight_reps'),
            ),
          );
      final sessionId = await db
          .into(db.workoutSessions)
          .insert(
            WorkoutSessionsCompanion.insert(startedAt: DateTime(2026, 8)),
          );
      final weId = await db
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
              workoutExerciseId: weId,
              setIndex: 0,
              weightKg: 60,
              reps: 8,
            ),
          );
      final we = await (db.select(
        db.workoutExercises,
      )..where((t) => t.id.equals(weId))).getSingle();
      final exercise = await (db.select(
        db.exerciseCatalog,
      )..where((t) => t.id.equals(exerciseId))).getSingle();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            appDatabaseProvider.overrideWithValue(db),
            workoutTargetsProvider(
              weId,
            ).overrideWith((ref) => Stream.value(const <int, WorkoutTarget>{})),
          ],
          child: MaterialApp(
            theme: _theme(HxDesign.sage),
            home: Scaffold(
              body: SingleChildScrollView(
                child: ActiveExerciseCard(
                  workoutExercise: we,
                  exercise: exercise,
                  onRemove: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(HxPlateBar), findsOneWidget);
      expect(_plates, findsNothing);

      await tester.tap(find.byType(HxSetTick));
      // No time passes: the write does not wait for the drawing.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      final saved = await tester.runAsync(
        () => (db.select(
          db.setEntries,
        )..where((t) => t.id.equals(setId))).getSingle(),
      );
      expect(saved!.isCompleted, isTrue);

      await tester.pumpAndSettle();
      expect(_plates, findsNWidgets(2));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });
  });
}
