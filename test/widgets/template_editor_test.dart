import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/workouts/data/template_supersets_repository.dart';
import 'package:herculex/features/workouts/data/templates_repository.dart';
import 'package:herculex/features/workouts/presentation/sheets/reorder_exercises_sheet.dart';
import 'package:herculex/features/workouts/presentation/views/template_builder_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/test_database.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late TemplatesRepository repo;
  late WorkoutTemplateData template;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = await openTestDatabase();
    repo = TemplatesRepository(db);
    template = await repo.createTemplate(name: 'Upper');
  });

  tearDown(() => db.close());

  Future<int> exercise(String name) => db
      .into(db.exerciseCatalog)
      .insert(
        ExerciseCatalogCompanion.insert(
          name: name,
          primaryMuscle: 'Chest',
          equipment: 'Barbell',
          mechanics: 'compound',
          force: 'push',
          plane: 'sagittal',
          movementPattern: const Value('push'),
        ),
      );

  Future<void> open(
    WidgetTester tester, {
    double width = 360,
    double height = 900,
  }) async {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final container = ProviderContainer(
      overrides: [appDatabaseProvider.overrideWithValue(db)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: TemplateBuilderView(existing: template, returnsSelection: true),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Lets the repository finish a write the tap started: it completes on the
  /// real event loop, not on pumped frames.
  Future<void> dbSettles(WidgetTester tester) async {
    // A transaction hops between the fake and the real event loop several
    // times, so alternate until it has had room to finish.
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  Future<List<int>> order() async => [
    for (final te in await (db.select(
      db.templateExercises,
    )..orderBy([(t) => OrderingTerm(expression: t.orderIndex)])).get())
      te.id,
  ];

  Future<List<int?>> groups() async => [
    for (final te in await (db.select(
      db.templateExercises,
    )..orderBy([(t) => OrderingTerm(expression: t.orderIndex)])).get())
      te.supersetGroup,
  ];

  testWidgets('Add Exercise is a pill at the top and again below the list', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('Add Exercise'), findsOneWidget);

    await repo.addExerciseToTemplate(
      templateId: template.id,
      exerciseId: await exercise('Bench Press'),
    );
    await tester.pumpAndSettle();

    expect(find.text('Add Exercise'), findsNWidgets(2));
    final top = tester.getTopLeft(find.text('Add Exercise').first).dy;
    final bottom = tester.getTopLeft(find.text('Add Exercise').last).dy;
    final name = tester.getTopLeft(find.text('Bench Press')).dy;
    expect(top, lessThan(name));
    expect(bottom, greaterThan(name));
  });

  testWidgets(
    'a long exercise name gets the width and the controls drop below',
    (tester) async {
      const longName = 'Incline Smith Machine Neutral Grip Press With Pause';
      await repo.addExerciseToTemplate(
        templateId: template.id,
        exerciseId: await exercise(longName),
      );
      await open(tester);

      final nameBox = tester.getRect(find.text(longName));
      expect(nameBox.width, greaterThan(200));
      final swap = tester.getTopLeft(find.byTooltip('Substitute exercise'));
      expect(swap.dy, greaterThanOrEqualTo(nameBox.bottom));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a set shows its type in words and the menu changes it', (
    tester,
  ) async {
    await repo.addExerciseToTemplate(
      templateId: template.id,
      exerciseId: await exercise('Bench Press'),
      targetSets: 2,
    );
    // The set-type sheet itself needs a regular phone width.
    await open(tester, width: 412);

    expect(find.text('Normal'), findsNWidgets(2));
    await tester.tap(find.text('Normal').first);
    await tester.pumpAndSettle();
    // The shared sheet overflows by a pixel or two under the test font; it is
    // not part of this screen.
    tester.takeException();
    await tester.tap(find.text('Warmup Set').first);
    await dbSettles(tester);

    expect(find.text('Warm-up'), findsOneWidget);
    final sets = await db.select(db.templateSets).get();
    expect(sets.where((s) => s.isWarmup), hasLength(1));
  });

  testWidgets('Superset with next links two exercises and splits them again', (
    tester,
  ) async {
    for (final name in ['Bench Press', 'Row']) {
      await repo.addExerciseToTemplate(
        templateId: template.id,
        exerciseId: await exercise(name),
      );
    }
    // Tall enough that both cards and the link between them are on screen.
    await open(tester, height: 2400);

    await tester.tap(find.text('Superset with next'));
    await dbSettles(tester);
    final linked = await groups();
    expect(linked[0], isNotNull);
    expect(linked[1], linked[0]);

    await tester.tap(find.text('Superset · tap to split'));
    await dbSettles(tester);
    expect(await groups(), [null, null]);
    expect(find.text('Superset with next'), findsOneWidget);
  });

  testWidgets('exercises change places, and a superset moves as one', (
    tester,
  ) async {
    final ids = <String, int>{};
    for (final name in ['Bench Press', 'Row', 'Curl']) {
      ids[name] = await repo.addExerciseToTemplate(
        templateId: template.id,
        exerciseId: await exercise(name),
      );
    }
    await TemplateSupersetsRepository(
      db,
    ).linkWithNextExercise(template.id, ids['Bench Press']!);
    await open(tester, width: 412, height: 2400);

    await tester.tap(find.byTooltip('Reorder exercises').first);
    await tester.pumpAndSettle();
    expect(find.text('SUPERSET'), findsOneWidget);
    // Two rows: the superset, and the curl, dragged by its dots to the top.
    final grips = find.descendant(
      of: find.byType(ReorderExercisesSheet),
      matching: find.byIcon(Icons.drag_indicator),
    );
    expect(grips, findsNWidgets(2));
    final drag = await tester.startGesture(tester.getCenter(grips.last));
    await tester.pump(const Duration(milliseconds: 50));
    for (var i = 0; i < 10; i++) {
      await drag.moveBy(const Offset(0, -20));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await drag.up();
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(ReorderExercisesSheet),
        matching: find.text('Done'),
      ),
    );
    await dbSettles(tester);

    expect(await order(), [ids['Curl'], ids['Bench Press'], ids['Row']]);
    final linked = await groups();
    expect(linked.first, isNull);
    expect(linked[1], isNotNull);
    expect(linked[1], linked[2]);
    expect(
      tester.getTopLeft(find.text('Curl')).dy,
      lessThan(tester.getTopLeft(find.text('Bench Press')).dy),
    );
    expect(find.text('Superset · tap to split'), findsOneWidget);
  });

  test('an exercise added after one was removed comes last', () async {
    final first = await repo.addExerciseToTemplate(
      templateId: template.id,
      exerciseId: await exercise('Bench Press'),
    );
    final kept = [
      for (final name in ['Row', 'Curl'])
        await repo.addExerciseToTemplate(
          templateId: template.id,
          exerciseId: await exercise(name),
        ),
    ];
    await repo.removeExerciseFromTemplate(first);
    final added = await repo.addExerciseToTemplate(
      templateId: template.id,
      exerciseId: await exercise('Dip'),
    );
    final rows = await repo.watchTemplateExercises(template.id).first;
    expect([for (final r in rows) r.id], [...kept, added]);
    expect({for (final r in rows) r.orderIndex}, hasLength(3));
  });

  group('leaving the editor', () {
    late Object? result;

    /// Opens the editor over a first page, the way the app does.
    Future<void> push(WidgetTester tester, {bool isNew = false}) async {
      result = 'still open';
      tester.view.physicalSize = const Size(412, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final container = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () async => result = await Navigator.push<Object?>(
                  context,
                  MaterialPageRoute<Object?>(
                    builder: (_) =>
                        TemplateBuilderView(existing: template, isNew: isNew),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await dbSettles(tester);
    }

    Future<void> back(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
    }

    Future<int> exerciseCount() async =>
        (await db.select(db.templateExercises).get()).length;

    Future<List<String>> names() async => [
      for (final t in await db.select(db.workoutTemplates).get()) t.name,
    ];

    setUp(() async {
      for (final name in ['Bench Press', 'Row']) {
        await repo.addExerciseToTemplate(
          templateId: template.id,
          exerciseId: await exercise(name),
        );
      }
    });

    testWidgets('with nothing changed it just closes', (tester) async {
      await push(tester);
      await back(tester);
      expect(find.text('Save your changes?'), findsNothing);
      expect(find.text('open'), findsOneWidget);
      expect(result, isNull);
    });

    testWidgets('Discard puts the template back as it was', (tester) async {
      await push(tester);
      await tester.tap(find.text('Superset with next'));
      await dbSettles(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Upper'), 'Lower');
      await tester.pump();

      await back(tester);
      expect(find.text('Save your changes?'), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(find.text('Edit Template'), findsWidgets);
      expect((await groups()).first, isNotNull);

      await back(tester);
      await tester.tap(find.text('Discard'));
      await dbSettles(tester);
      expect(find.text('open'), findsOneWidget);
      expect(result, isNull);
      expect(await groups(), [null, null]);
      expect(await names(), ['Upper']);
    });

    testWidgets('Discard takes a new order back too', (tester) async {
      final before = await order();
      await push(tester);
      await repo.reorderTemplateExercises(
        template.id,
        before.reversed.toList(),
      );
      await dbSettles(tester);
      await back(tester);
      await tester.tap(find.text('Discard'));
      await dbSettles(tester);
      expect(await order(), before);
    });

    testWidgets('Save keeps the changes, a cleared note too', (tester) async {
      await repo.updateTemplate(template.id, notes: 'heavy');
      template = await db.select(db.workoutTemplates).getSingle();
      await push(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Upper'), 'Lower');
      await tester.enterText(find.widgetWithText(TextField, 'heavy'), '');
      await tester.pump();

      await back(tester);
      await tester.tap(find.text('Save'));
      await dbSettles(tester);
      expect(find.text('open'), findsOneWidget);
      final saved = await db.select(db.workoutTemplates).getSingle();
      expect(saved.name, 'Lower');
      expect(saved.notes, isNull);
      expect(await exerciseCount(), 2);
    });

    testWidgets('the save button saves and closes without asking', (
      tester,
    ) async {
      await push(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Upper'), 'Lower');
      await tester.pump();
      await tester.tap(find.text('Save template'));
      await dbSettles(tester);
      expect(find.text('open'), findsOneWidget);
      expect(await names(), ['Lower']);
    });

    testWidgets('a saved template far down the page can still be saved', (
      tester,
    ) async {
      await push(tester);
      tester.view.physicalSize = const Size(412, 800);
      await tester.pumpAndSettle();
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
      await tester.pumpAndSettle();
      expect(find.text('Save template').hitTestable(), findsOneWidget);

      // Kept above the keyboard too.
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      expect(
        tester.getBottomLeft(find.text('Save template')).dy,
        lessThan(500),
      );
      await tester.tap(find.text('Save template'));
      await dbSettles(tester);
      expect(find.text('open'), findsOneWidget);
    });

    testWidgets(
      'changed kilograms and reps are there when it is opened again',
      (tester) async {
        await push(tester);
        Finder field(String hint) => find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.hintText == hint,
        );
        String shown(String hint, int i) =>
            tester.widget<TextField>(field(hint).at(i)).controller!.text;

        await tester.enterText(field('kg').first, '12,5');
        await dbSettles(tester);
        expect(shown('kg', 0), '12,5', reason: 'typing is left alone');
        await tester.enterText(field('reps').first, '7');
        await tester.enterText(field('kg').at(1), '22.25');
        await tester.enterText(field('reps').at(1), '');
        await dbSettles(tester);
        await tester.tap(find.text('Save template'));
        await dbSettles(tester);

        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        await dbSettles(tester);
        expect(shown('kg', 0), '12.5');
        expect(shown('reps', 0), '7');
        expect(shown('kg', 1), '22.25');
        expect(shown('reps', 1), '');
      },
    );

    testWidgets('a new template that is discarded is not kept', (tester) async {
      await push(tester, isNew: true);
      await back(tester);
      expect(find.text('Save this template?'), findsOneWidget);
      await tester.tap(find.text('Discard'));
      await dbSettles(tester);
      expect(find.text('open'), findsOneWidget);
      expect(await names(), isEmpty);
      expect(await exerciseCount(), 0);
    });
  });
}
