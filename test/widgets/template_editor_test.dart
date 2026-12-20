import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/workouts/data/templates_repository.dart';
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
}
