import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/components/hx_doodle.dart';
import 'package:herculex/design_system/motion/hx_burst.dart';
import 'package:herculex/design_system/motion/hx_motion_scope.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/sleep/presentation/views/sleep_wind_down_view.dart';
import 'package:herculex/features/workout_import/application/health_import_providers.dart';
import 'package:herculex/features/workout_import/domain/health_workout.dart';
import 'package:herculex/features/workout_import/domain/imported_workout.dart';
import 'package:herculex/features/workout_import/presentation/missed_workout_card.dart';
import 'package:herculex/features/workout_scan/application/workout_scan_controller.dart';
import 'package:herculex/features/workout_scan/presentation/scan_text_panel.dart';
import 'package:herculex/features/workout_scan/presentation/workout_scan_view.dart';
import 'package:herculex/features/workouts/application/rest_timer_controller.dart';
import 'package:herculex/features/workouts/presentation/views/full_screen_rest_timer_view.dart';
import 'package:herculex/features/workouts/presentation/views/workout_finish_view.dart';
import 'package:herculex/features/workouts/presentation/views/workouts_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_clock.dart';
import '../support/test_database.dart';

/// The three ways a screen can look.
enum _Look { sage, drawingsOff, standard }

final _themes = {
  for (final look in _Look.values)
    look: AppTheme.buildTheme(
      Brightness.light,
      AppColorTheme.classicBlue,
      look == _Look.standard ? HxDesign.standard : HxDesign.sage,
      look != _Look.drawingsOff,
    ),
};

Finder _drawing(HxDoodleId id) =>
    find.byWidgetPredicate((w) => w is HxDoodle && w.id == id);

void _phone(WidgetTester tester, {double height = 844}) {
  tester.view.physicalSize = Size(390, height) * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

/// Lets database reads, plugin replies and short timers finish. Not
/// pumpAndSettle: some of these screens tick every second.
Future<void> _settle(WidgetTester tester, {int frames = 14}) async {
  for (var i = 0; i < frames; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 15)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

class _Reading extends WorkoutScanController {
  @override
  WorkoutScanState build() => const ScanReading([], text: 'Bench 5x5');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late SharedPreferences prefs;
  late FakeClock clock;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    db = await openTestDatabase();
    clock = FakeClock(DateTime(2026, 12, 18, 20));
  });

  tearDown(() => db.close());

  Future<void> pump(
    WidgetTester tester,
    _Look look,
    Widget home, {
    List<Override> overrides = const [],
    GlobalKey<NavigatorState>? navigator,
    bool calm = false,
  }) => tester.pumpWidget(
    ProviderScope(
      // A key, so a second look in one test starts from scratch.
      key: ValueKey(look),
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        appDatabaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(clock),
        platformCapabilitiesProvider.overrideWithValue(
          const PlatformCapabilities(
            isWeb: false,
            platform: TargetPlatform.iOS,
          ),
        ),
        ...overrides,
      ],
      child: MaterialApp(
        key: ValueKey(look),
        theme: _themes[look],
        navigatorKey: navigator,
        builder: (context, child) => HxMotionScope(calm: calm, child: child!),
        home: home,
      ),
    ),
  );

  /// Takes the screen down and lets its timers run out.
  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await _settle(tester);
    await tester.pump(const Duration(seconds: 8));
  }

  testWidgets('the found-workout card has a figure with a watch', (t) async {
    _phone(t);
    final workout = HealthWorkout(
      id: 'lift',
      activity: 'Strength training',
      start: DateTime(2026, 12, 17, 18),
      end: DateTime(2026, 12, 17, 19),
      appId: 'com.apple.health',
      appName: 'Apple Watch',
      kcal: 320,
    );
    for (final look in _Look.values) {
      await pump(
        t,
        look,
        const Scaffold(body: SingleChildScrollView(child: MissedWorkoutCard())),
        overrides: [
          missedHealthWorkoutsProvider.overrideWith((ref) async => [workout]),
          healthImportSourceProvider.overrideWithValue(
            ImportSource.appleHealth,
          ),
        ],
      );
      // Long enough for the figure's two breaths.
      await _settle(t, frames: 60);
      expect(
        _drawing(HxDoodleId.foundWorkout),
        look == _Look.sage ? findsOneWidget : findsNothing,
        reason: look.name,
      );
      expect(find.text('Save without exercises'), findsOneWidget);
      expect(t.binding.hasScheduledFrame, isFalse, reason: look.name);
      expect(t.takeException(), isNull);
      await close(t);
    }
  });

  testWidgets('pasting and reading text show a figure writing', (t) async {
    _phone(t);
    for (final look in _Look.values) {
      final expected = look == _Look.sage ? findsOneWidget : findsNothing;
      await pump(
        t,
        look,
        const Scaffold(body: SingleChildScrollView(child: ScanTextPanel())),
      );
      await _settle(t, frames: 60);
      expect(_drawing(HxDoodleId.notebook), expected, reason: look.name);
      expect(find.byKey(const ValueKey('scan-read-text')), findsOneWidget);
      expect(t.binding.hasScheduledFrame, isFalse, reason: look.name);
      await close(t);

      await pump(
        t,
        look,
        const WorkoutScanView(startWithText: true),
        overrides: [workoutScanControllerProvider.overrideWith(_Reading.new)],
      );
      await _settle(t);
      expect(_drawing(HxDoodleId.notebook), expected, reason: look.name);
      expect(find.text('Reading your workout…'), findsOneWidget);
      expect(t.takeException(), isNull);
      await close(t);
    }
  });

  group('rest timer', () {
    late WorkoutSessionData session;
    late WorkoutExerciseData exercise;
    late List<SetEntryData> sets;

    setUp(() async {
      final exerciseId = await db
          .into(db.exerciseCatalog)
          .insert(
            ExerciseCatalogCompanion.insert(
              name: 'Back Squat',
              primaryMuscle: 'Quads',
              equipment: 'barbell',
              mechanics: 'compound',
              force: 'push',
              plane: 'axial',
            ),
          );
      final sessionId = await db
          .into(db.workoutSessions)
          .insert(
            WorkoutSessionsCompanion.insert(
              startedAt: DateTime(2026, 12, 18, 19),
            ),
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
      await db
          .into(db.setEntries)
          .insert(
            SetEntriesCompanion.insert(
              workoutExerciseId: weId,
              setIndex: 0,
              weightKg: 100,
              reps: 5,
            ),
          );
      session = await db.select(db.workoutSessions).getSingle();
      exercise = await db.select(db.workoutExercises).getSingle();
      sets = await db.select(db.setEntries).get();
    });

    Widget view() => FullScreenRestTimerView(
      session: session,
      restTimer: RestTimerState(
        endsAt: clock.now().add(const Duration(seconds: 90)),
        targetSeconds: 120,
      ),
      currentExercise: null,
      currentWe: exercise,
      exercises: [exercise],
      currentSets: sets,
      onMinimize: () {},
      onStartNext: () {},
      onOpenRpe: (_) async {},
    );

    testWidgets('a figure rests below the buttons and moves nothing', (
      t,
    ) async {
      _phone(t);
      final places = <_Look, List<Rect>>{};
      for (final look in [_Look.sage, _Look.drawingsOff]) {
        await pump(t, look, view());
        await _settle(t, frames: 60);
        places[look] = [
          for (final text in ['1:30', '−15s', '+30s', 'Start next set'])
            t.getRect(find.text(text)),
        ];
        expect(
          _drawing(HxDoodleId.rest),
          look == _Look.sage ? findsOneWidget : findsNothing,
        );
        if (look == _Look.sage) {
          expect(
            t.getRect(_drawing(HxDoodleId.rest)).top,
            greaterThanOrEqualTo(t.getRect(find.text('+30s')).bottom),
          );
        }
        expect(t.takeException(), isNull);
        await close(t);
      }
      expect(places[_Look.sage], places[_Look.drawingsOff]);
    });

    testWidgets('a short screen and Standard have no figure', (t) async {
      _phone(t, height: 600);
      await pump(t, _Look.sage, view());
      await _settle(t);
      expect(_drawing(HxDoodleId.rest), findsNothing);
      expect(t.takeException(), isNull);
      await close(t);

      _phone(t);
      await pump(t, _Look.standard, view());
      await _settle(t);
      expect(_drawing(HxDoodleId.rest), findsNothing);
      await close(t);
    });
  });

  group('workout finished', () {
    late int sessionId;

    setUp(() async {
      sessionId = await db
          .into(db.workoutSessions)
          .insert(
            WorkoutSessionsCompanion.insert(
              name: const Value('Push day'),
              startedAt: DateTime(2026, 12, 18, 18),
              endedAt: Value(DateTime(2026, 12, 18, 19)),
            ),
          );
    });

    /// Opens the finish screen and stops on its first frame with content.
    Future<void> open(WidgetTester t, _Look look) async {
      final navigator = GlobalKey<NavigatorState>();
      await pump(t, look, const SizedBox(), navigator: navigator);
      navigator.currentState!.push(
        PageRouteBuilder<void>(
          transitionDuration: Duration.zero,
          pageBuilder: (_, _, _) => WorkoutFinishView(sessionId: sessionId),
        ),
      );
      for (var i = 0; i < 40 && find.text('Done').evaluate().isEmpty; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 15)),
        );
        await t.pump();
      }
    }

    testWidgets('a figure with raised arms pops in, with six dots', (t) async {
      _phone(t);
      for (final look in _Look.values) {
        await open(t, look);
        await _settle(t, frames: 5);
        final sage = look == _Look.sage;
        expect(
          _drawing(HxDoodleId.finished),
          sage ? findsOneWidget : findsNothing,
          reason: look.name,
        );
        expect(find.byType(HxBurst), sage ? findsOneWidget : findsNothing);
        expect(
          find.byKey(const ValueKey('hx-burst-dots')),
          sage ? findsOneWidget : findsNothing,
        );
        await _settle(t, frames: 30);
        expect(find.byKey(const ValueKey('hx-burst-dots')), findsNothing);
        expect(t.takeException(), isNull);
        await close(t);
      }
    });

    testWidgets('Done works from the first frame', (t) async {
      _phone(t);
      await open(t, _Look.sage);
      await t.tap(find.text('Done'));
      await _settle(t);
      expect(find.byType(WorkoutFinishView), findsNothing);
      await close(t);
    });
  });

  testWidgets('a moon rises once above Start on Wind down', (t) async {
    _phone(t);
    await pump(t, _Look.sage, const SleepWindDownView());
    await t.pump();
    final moon = _drawing(HxDoodleId.moon);
    expect(moon, findsOneWidget);
    final low = t.getRect(moon).top;
    await t.pump(const Duration(milliseconds: 900));
    final midway = t.getRect(moon).top;
    expect(midway, lessThan(low));
    await t.pump(const Duration(milliseconds: 950));
    await t.pump();
    expect(t.getRect(moon).top, lessThan(midway));
    expect(t.binding.hasScheduledFrame, isFalse);
    expect(
      t.getRect(moon).bottom,
      lessThanOrEqualTo(t.getRect(find.text('Start')).top),
    );
    await close(t);

    for (final look in [_Look.drawingsOff, _Look.standard]) {
      await pump(t, look, const SleepWindDownView());
      await t.pumpAndSettle();
      expect(moon, findsNothing, reason: look.name);
      await close(t);
    }
  });

  testWidgets('empty History has a figure stretching', (t) async {
    _phone(t);
    for (final look in _Look.values) {
      await pump(t, look, const Scaffold(body: WorkoutsView()));
      await _settle(t, frames: 60);
      expect(find.text('No completed workouts yet'), findsOneWidget);
      final sage = look == _Look.sage;
      expect(
        _drawing(HxDoodleId.stretch),
        sage ? findsOneWidget : findsNothing,
        reason: look.name,
      );
      expect(
        find.byIcon(Icons.fitness_center_outlined),
        sage ? findsNothing : findsWidgets,
      );
      expect(t.takeException(), isNull);
      await close(t);
    }
  });
}
