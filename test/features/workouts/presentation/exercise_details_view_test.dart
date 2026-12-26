import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/features/workouts/presentation/views/exercise_details_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../support/test_database.dart';
import '../support/exercise_history_seed.dart';

/// Set to a folder to have the test save a screenshot of every tab there:
/// `--dart-define=EXERCISE_SHOTS=<dir>`.
const _shots = String.fromEnvironment('EXERCISE_SHOTS');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    db = await openTestDatabase();
  });

  tearDown(() => db.close());

  Future<void> settle(WidgetTester tester, {int frames = 20}) async {
    for (var i = 0; i < frames; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 15)),
      );
      await tester.pump(const Duration(milliseconds: 60));
    }
  }

  Future<void> loadFonts() async {
    for (final (family, file) in [
      ('Manrope', 'assets/fonts/Manrope-Variable.ttf'),
      ('SpaceGrotesk', 'assets/fonts/SpaceGrotesk-Variable.ttf'),
    ]) {
      final bytes = File(file).readAsBytesSync();
      await (FontLoader(
        family,
      )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
    }
  }

  final boundary = GlobalKey();

  Future<void> shoot(WidgetTester tester, String name) async {
    if (_shots.isEmpty) return;
    await tester.runAsync(() async {
      final render =
          boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await render.toImage(pixelRatio: 1.5);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$_shots/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
    });
  }

  Future<int> seed() async {
    final exerciseId = await seedExercise(db, name: 'Demo Bench Press');
    final now = DateTime.now();
    DateTime daysAgo(int days) => now.subtract(Duration(days: days));
    final plan = <(int, String, List<SeedSet>)>[
      (80, 'Push Day A', [work(90, 6), work(90, 5)]),
      (66, 'Push Day A', [work(92.5, 6), work(90, 6)]),
      (52, 'Heavy Singles', [warmup(60, 8), work(100, 2), work(105, 2)]),
      (38, 'Push Day A', [work(95, 6), work(90, 6)]),
      (24, 'Upper Strength', [work(95, 6), work(95, 6), work(90, 6)]),
      (11, 'Push Day A', [work(97.5, 6), work(97.5, 5)]),
      (
        4,
        'Push Day A',
        [
          warmup(60, 10),
          work(100, 6, rpeX10: 85),
          work(100, 5, rpeX10: 90),
          work(95, 6, rpeX10: 90),
        ],
      ),
    ];
    for (final (days, name, sets) in plan) {
      await seedWorkout(
        db,
        exerciseId: exerciseId,
        start: daysAgo(days),
        sets: sets,
        name: name,
      );
    }
    return exerciseId;
  }

  Future<void> pump(WidgetTester tester, int exerciseId) async {
    tester.view
      ..physicalSize = const Size(390 * 3, 1700 * 3)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          appDatabaseProvider.overrideWithValue(db),
        ],
        child: RepaintBoundary(
          key: boundary,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: AppTheme.darkTheme,
            home: DecoratedBox(
              decoration: const BoxDecoration(color: Color(0xFF091322)),
              child: ExerciseDetailsView(exerciseId: exerciseId),
            ),
          ),
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  }

  testWidgets('overview, history and setup show a trained exercise', (
    tester,
  ) async {
    await tester.runAsync(loadFonts);
    final exerciseId = (await tester.runAsync(seed))!;
    await pump(tester, exerciseId);

    // Overview.
    expect(find.text('Est. 1RM'), findsOneWidget);
    expect(find.text('Estimated 1RM'), findsOneWidget);
    expect(find.text('Personal records'), findsOneWidget);
    expect(find.text('Heaviest weight'), findsOneWidget);
    expect(find.textContaining('Next session'), findsOneWidget);
    expect(find.text('By equipment'), findsOneWidget);
    await shoot(tester, 'overview');

    await tester.tap(find.text('Volume'));
    await settle(tester, frames: 4);
    expect(find.text('Session volume'), findsOneWidget);

    // History: the newest session is open.
    await tester.tap(find.text('History'));
    await settle(tester);
    expect(find.text('working sets'), findsOneWidget);
    expect(find.text('WEIGHT × REPS'), findsOneWidget);
    expect(find.text('Open workout'), findsOneWidget);
    expect(find.text('Heavy Singles'), findsOneWidget);
    await shoot(tester, 'history');

    await tester.tap(find.text('PRs only'));
    await settle(tester, frames: 4);
    // Only the sessions that beat an earlier one remain.
    expect(find.text('Upper Strength'), findsNothing);
    expect(find.text('Heavy Singles'), findsOneWidget);

    await tester.tap(find.text('Setup'));
    await settle(tester);
    expect(find.text('Programming preference'), findsOneWidget);
    expect(find.text('Progression Strategy'), findsOneWidget);
    expect(find.text('Movement details'), findsOneWidget);

    expect(tester.takeException(), isNull);
    await unmount(tester);
  });

  testWidgets('an untrained exercise says so instead of showing zeros', (
    tester,
  ) async {
    final exerciseId = (await tester.runAsync(() => seedExercise(db)))!;
    await pump(tester, exerciseId);

    expect(find.textContaining('Finish a workout'), findsOneWidget);
    expect(find.text('Est. 1RM'), findsNothing);
    expect(tester.takeException(), isNull);
    await unmount(tester);
  });

  group('your own 1RM', () {
    Future<void> type(WidgetTester tester, String kg) async {
      await settle(tester, frames: 5);
      await tester.enterText(find.byType(TextField), kg);
      await tester.pump();
      await tester.tap(find.text('Save'));
      await settle(tester, frames: 8);
    }

    testWidgets('replaces the estimate, and can be taken back', (tester) async {
      final exerciseId = (await tester.runAsync(seed))!;
      await pump(tester, exerciseId);

      await tester.tap(find.text('Est. 1RM'));
      await settle(tester, frames: 5);
      expect(
        find.textContaining('from your set of 100 kg × 6'),
        findsOneWidget,
        reason: 'says where the estimate comes from',
      );
      expect(find.text('Use the estimate'), findsNothing);
      await type(tester, '125');

      expect(find.text('Est. 1RM'), findsNothing);
      expect(find.text('1RM'), findsOneWidget);
      expect(find.text('Set by you'), findsNWidgets(2));
      expect(find.text('Your 1RM'), findsOneWidget);
      expect(find.text('125 kg'), findsWidgets);
      expect(
        prefs.getKeys().where((k) => k.startsWith('own_1rm_')),
        hasLength(1),
      );

      await tester.tap(find.text('1RM'));
      await settle(tester, frames: 5);
      await tester.tap(find.text('Use the estimate'));
      await settle(tester, frames: 8);
      expect(find.text('Est. 1RM'), findsOneWidget);
      expect(find.text('Set by you'), findsNothing);
      expect(prefs.getKeys(), isEmpty);
      expect(tester.takeException(), isNull);
      await unmount(tester);
    });

    testWidgets('can be set before the first workout', (tester) async {
      final exerciseId = (await tester.runAsync(() => seedExercise(db)))!;
      await pump(tester, exerciseId);
      await tester.tap(find.text('Set your 1RM'));
      await type(tester, '80');
      expect(find.text('1RM 80 kg · Set by you'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await unmount(tester);
    });
  });
}
