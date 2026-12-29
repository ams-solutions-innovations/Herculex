import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/features/workouts/data/templates_repository.dart';
import 'package:herculex/features/workouts/data/workouts_repository.dart';
import 'package:herculex/features/workouts/presentation/views/workouts_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/card_harness.dart' show loadAppFonts;
import '../support/test_database.dart';

void main() {
  late AppDatabase db;
  late SharedPreferences prefs;

  setUp(() async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('com.example.herculex/wear'),
      (_) async => null,
    );
    messenger.setMockMessageHandler(
      'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
      (_) async => const StandardMessageCodec().encodeMessage([null]),
    );
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    db = await openTestDatabase();
  });

  tearDown(() => db.close());

  /// `pumpAndSettle` never settles: the elapsed readout ticks every second.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 15)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  testWidgets('the finish dialog asks about an added exercise', (tester) async {
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(loadAppFonts);
    await tester.runAsync(() async {
      final templates = TemplatesRepository(db);
      Future<int> exercise(String name) => db
          .into(db.exerciseCatalog)
          .insert(
            ExerciseCatalogCompanion.insert(
              name: name,
              slug: Value(name),
              primaryMuscle: 'Chest',
              equipment: 'Barbell',
              mechanics: 'compound',
              force: 'push',
              plane: 'horizontal',
            ),
          );
      final planned = await exercise('Keep test press');
      final added = await exercise('Keep test fly');
      final templateId = (await templates.createTemplate(name: 'Push A')).id;
      await templates.addExerciseToTemplate(
        templateId: templateId,
        exerciseId: planned,
      );
      final sessionId = await templates.startSessionFromTemplate(templateId);
      await WorkoutsRepository(
        db,
        const SystemClock(),
      ).addExerciseToSession(sessionId: sessionId, exerciseId: added);
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          appDatabaseProvider.overrideWithValue(db),
        ],
        child: MaterialApp(
          theme: AppTheme.buildTheme(Brightness.light),
          home: const Scaffold(body: WorkoutsView()),
        ),
      ),
    );
    await settle(tester);
    await tester.tap(find.text('Finish'));
    await settle(tester);

    expect(find.text('Keep in Push A?'), findsOneWidget);
    expect(find.text('Keep test fly'), findsWidgets);

    await tester.tap(find.text('Keep in routine'));
    await settle(tester);
    expect(find.text('Push A updated'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  });
}
