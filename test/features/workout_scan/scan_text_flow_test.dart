import 'dart:io';

import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/data/local/exercise_importer.dart';
import 'package:herculex/features/health/application/health_providers.dart';
import 'package:herculex/features/health/data/health_grant_store.dart';
import 'package:herculex/features/health/data/health_service.dart';
import 'package:herculex/features/workout_import/application/health_import_providers.dart';
import 'package:herculex/features/workout_import/application/workout_import_providers.dart';
import 'package:herculex/features/workout_import/data/workout_import_repository.dart';
import 'package:herculex/features/workout_import/domain/imported_workout.dart';
import 'package:herculex/features/workout_scan/application/workout_scan_controller.dart';
import 'package:herculex/features/workout_scan/domain/exercise_suggestions.dart';
import 'package:herculex/features/workout_scan/domain/scan_window.dart';
import 'package:herculex/features/workout_scan/presentation/workout_scan_view.dart';
import 'package:herculex/features/workouts/data/workouts_repository.dart';
import 'package:herculex/features/workouts/domain/watch_exercise_resolver.dart'
    show ResolvableExercise;
import 'package:herculex/services/ai/gemini_backend_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
import '../../support/fake_health_adapter.dart';
import '../../support/test_database.dart';

final _fixture = File(
  'test/fixtures/hevy_text/kettlebell_circuit.txt',
).readAsStringSync();

const _bench = '''
Push
Wednesday, Dec 23, 2026 at 18:00

Bench Press (Barbell)
Set 1: 80 kg x 5
Set 2: 80 kg x 5

Pull Up
Set 1: 8 reps
''';

const _noText =
    'No exercises found in that text. Paste the whole workout, with its sets.';

/// The Apple Health summary the sample text is pasted into.
final _start = DateTime(2026, 12, 23, 17, 55);
final _end = DateTime(2026, 12, 23, 19);

/// The AI finds no workout in anything the phone could not read.
class _NothingToRead extends UnconfiguredGeminiBackend {
  @override
  Future<Map<String, dynamic>> analyzeWorkoutText(String text) async => const {
    'exercises': <Object>[],
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late FakeClock clock;
  late FakeHealthAdapter health;
  late SharedPreferences prefs;

  setUp(() async {
    db = await openTestDatabase();
    await ExerciseImporter.runFromJson(
      db,
      File('assets/data/exercises.json').readAsStringSync(),
    );
    clock = FakeClock(DateTime(2026, 12, 23, 23));
    health = FakeHealthAdapter();
    SharedPreferences.setMockInitialValues({'health_access_granted_v1': true});
    prefs = await SharedPreferences.getInstance();
  });

  tearDown(() => db.close());

  List<Override> overrides() => [
    geminiBackendProvider.overrideWithValue(_NothingToRead()),
    sharedPreferencesProvider.overrideWithValue(prefs),
    appDatabaseProvider.overrideWithValue(db),
    clockProvider.overrideWithValue(clock),
    platformCapabilitiesProvider.overrideWithValue(
      const PlatformCapabilities(isWeb: false, platform: TargetPlatform.iOS),
    ),
    healthServiceProvider.overrideWithValue(
      HealthService(db, clock, health: health, grants: HealthGrantStore(prefs)),
    ),
  ];

  Future<List<WorkoutSessionData>> sessions() =>
      (db.select(db.workoutSessions)..where((s) => s.deletedAt.isNull())).get();

  /// The exercise names of one session, in order.
  Future<List<String>> exercisesOf(int sessionId) async {
    final rows =
        await (db.select(db.workoutExercises)
              ..where((e) => e.sessionId.equals(sessionId))
              ..orderBy([(e) => OrderingTerm(expression: e.orderIndex)]))
            .get();
    final catalog = await db.select(db.exerciseCatalog).get();
    final names = {for (final c in catalog) c.id: c.name};
    return [for (final row in rows) names[row.exerciseId]!];
  }

  /// One Apple Health summary: 17:55 to 19:00, 412 kcal, no sets.
  Future<WorkoutSessionData> summary() async {
    await WorkoutImportRepository(
      db,
      WorkoutsRepository(db, clock),
    ).importWorkouts(ImportSource.appleHealth, [
      ImportedWorkout(
        externalId: 'mixed',
        title: 'Mixed cardio',
        startedAt: _start,
        endedAt: _end,
        caloriesKcal: 412,
        exercises: const [],
      ),
    ]);
    return (await sessions()).single;
  }

  ScanWindow windowOf(WorkoutSessionData s) => ScanWindow(
    startedAt: s.startedAt,
    endedAt: s.endedAt!,
    caloriesKcal: s.caloriesBurned,
    sessionId: s.id,
  );

  group('reading and logging', () {
    late ProviderContainer container;

    setUp(() {
      container = ProviderContainer(overrides: overrides());
      // The screen keeps the autoDispose controller alive.
      container.listen(workoutScanControllerProvider, (_, _) {});
      addTearDown(container.dispose);
    });

    WorkoutScanController scan() =>
        container.read(workoutScanControllerProvider.notifier);

    ScanReview review() =>
        container.read(workoutScanControllerProvider) as ScanReview;

    test('a failed reading keeps the text', () async {
      await scan().readText('see you at 6');
      final failed =
          container.read(workoutScanControllerProvider) as ScanFailed;
      expect(failed.message, _noText);
      expect(failed.text, 'see you at 6');
    });

    test('pasting into an Apple Health summary leaves one session', () async {
      final before = await summary();
      await scan().readText(_bench, window: windowOf(before));
      await scan().logAsWorkout();

      final s = (await sessions()).single;
      expect((s.startedAt, s.endedAt, s.caloriesBurned), (_start, _end, 412));
      expect(await exercisesOf(s.id), ['Barbell Bench Press', 'Pull-Up']);
      expect(importSourceOf(s.notes), ImportSource.text);

      final done = container.read(workoutScanControllerProvider) as ScanDone;
      expect(done.sessionId, s.id);
      final entry = container.read(importLogStoreProvider).entries().first;
      expect(entry.source, ImportSource.text);
    });

    test(
      'text whose start falls in an imported summary takes its times',
      () async {
        final before = await summary();
        await scan().readText(_bench);
        expect(review().window!.sessionId, before.id);
        expect(review().window!.startedAt, _start);
      },
    );

    test('a found workout pasted over is not offered again', () async {
      health.workouts = [
        workoutPoint(
          'found',
          start: DateTime(2026, 12, 23, 17, 58),
          length: const Duration(minutes: 45),
        ),
      ];
      final sub = container.listen(
        missedHealthWorkoutsProvider.future,
        (_, _) {},
      );
      expect(await sub.read(), hasLength(1));

      await scan().readText(_bench);
      expect(review().window!.healthId, 'found');
      expect(review().window!.endedAt, DateTime(2026, 12, 23, 18, 43));
      await scan().logAsWorkout();

      expect(
        await container.read(missedHealthWorkoutsProvider.future),
        isEmpty,
      );
      expect(
        container.read(handledHealthWorkoutsStoreProvider).ids(),
        contains('found'),
      );
      final s = (await sessions()).single;
      expect(s.caloriesBurned, 410);
    });

    test('a summary that already has exercises is never replaced', () async {
      final before = await summary();
      final catalog = await db.select(db.exerciseCatalog).get();
      await db
          .into(db.workoutExercises)
          .insert(
            WorkoutExercisesCompanion.insert(
              sessionId: before.id,
              exerciseId: catalog.first.id,
              orderIndex: 0,
            ),
          );

      await scan().readText(_bench);
      // Its times are not borrowed either: they would repeat its calories.
      expect(review().window!.sessionId, isNull);

      await scan().readText(_bench, window: windowOf(before));
      await scan().logAsWorkout();
      expect(await sessions(), hasLength(2));
      expect(await exercisesOf(before.id), hasLength(1));
    });

    test('a summary with a photo is kept', () async {
      final before = await summary();
      await (db.update(db.workoutSessions)
            ..where((s) => s.id.equals(before.id)))
          .write(const WorkoutSessionsCompanion(photoPath: Value('a.jpg')));
      await scan().readText(_bench);
      expect(review().window!.sessionId, isNull);
    });

    test('exercises that appear twice are logged twice, in order', () async {
      await scan().readText(_fixture);
      await scan().logAsWorkout();
      final names = await exercisesOf((await sessions()).single.id);
      expect(names, hasLength(11));
      expect(names.where((n) => n == 'Kettlebell Swing'), hasLength(2));
      expect(names[1], 'Kettlebell Swing');
      expect(names[4], 'Kettlebell Swing');
    });

    test('the estimate never ends later than now', () async {
      clock.set(DateTime(2026, 12, 23, 21, 30));
      await scan().readText(_fixture);
      expect(review().window!.startedAt, DateTime(2026, 12, 23, 21, 11));
      expect(review().window!.endedAt, DateTime(2026, 12, 23, 21, 30));
    });

    test('text with no date ends now', () async {
      await scan().readText('Bench Press\nSet 1: 80 kg x 5');
      expect(review().window!.endedAt, clock.now());
      expect(
        review().window!.startedAt,
        clock.now().subtract(const Duration(minutes: 15)),
      );
    });

    test('a set length stays when an exercise is removed', () async {
      await scan().readText(_fixture);
      scan().setTimes(length: const Duration(minutes: 8));
      await scan().removeExercise(10);
      expect(review().window!.endedAt, DateTime(2026, 12, 23, 21, 19));
    });
  });

  group('suggestions', () {
    ResolvableExercise e(int id, String name) =>
        ResolvableExercise(id: id, slug: null, name: name, aliases: const []);
    final catalog = [
      e(1, 'Barbell Bicep Curl'),
      e(2, 'Cable Bicep Curl'),
      e(3, 'Hammer Curl'),
      e(4, 'Dumbbell Curl'),
      e(5, 'Lying Leg Curl'),
      e(6, 'Kettlebell Swing'),
      e(7, 'Dumbbell Around the World'),
      e(8, 'Concentration Curl'),
    ];
    List<String> suggest(String title) => [
      for (final s in suggestExercises(title, catalog)) s.name,
    ];

    test('shared words rank first, equipment last', () {
      final curls = suggest('Kettlebell Curl');
      expect(curls, hasLength(3));
      expect(curls.first, 'Dumbbell Curl');
      // Sharing only the equipment is not a suggestion.
      expect(curls, isNot(contains('Kettlebell Swing')));
      expect(suggest('Kettlebell Around the World'), [
        'Dumbbell Around the World',
      ]);
    });

    test('nothing close gives nothing', () {
      expect(suggest('Zottman Raise'), isEmpty);
    });
  });

  group('the page', () {
    int? popped;
    const clipboard = 'Deadlift\nSet 1: 100 kg x 5';
    var clipboardReads = 0;

    setUp(() {
      popped = null;
      clipboardReads = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method != 'Clipboard.getData') return null;
            clipboardReads++;
            return {'text': clipboard};
          });
    });

    Future<void> run(
      WidgetTester tester,
      Future<void> Function() check, {
      ScanWindow? window,
    }) async {
      tester.view.physicalSize = const Size(2100, 7200);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, _) => Scaffold(
              body: TextButton(
                onPressed: () async =>
                    popped = await context.push<int>('/scan'),
                child: const Text('open'),
              ),
            ),
          ),
          GoRoute(
            path: '/scan',
            builder: (_, _) =>
                WorkoutScanView(startWithText: true, window: window),
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: overrides(),
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      try {
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        await check();
      } finally {
        // Drift streams must be gone before the database closes.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle(const Duration(seconds: 8));
      }
    }

    Future<void> read(WidgetTester tester, String text) async {
      await tester.enterText(find.byKey(const ValueKey('scan-text')), text);
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('scan-read-text')));
      await tester.pumpAndSettle();
    }

    testWidgets('paste, review, log, with catalog matches', (tester) async {
      await run(tester, () async {
        await read(tester, _bench);
        expect(find.text('Bench Press (Barbell)'), findsOneWidget);
        expect(find.text('Matches Barbell Bench Press'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('scan-log')));
        await tester.pumpAndSettle();
        expect(find.text('Logged “Push”'), findsOneWidget);
        expect((await sessions()).single.startedAt, DateTime(2026, 12, 23, 18));
      });
    });

    testWidgets('text that is no workout keeps the text and explains', (
      tester,
    ) async {
      await run(tester, () async {
        await read(tester, 'see you at 6');
        expect(find.text(_noText), findsOneWidget);
        expect(find.text('see you at 6'), findsOneWidget);
      });
    });

    testWidgets('the clipboard is read only when Paste is tapped', (
      tester,
    ) async {
      await run(tester, () async {
        expect(clipboardReads, 0);
        await tester.tap(find.byKey(const ValueKey('scan-paste')));
        await tester.pumpAndSettle();
        expect(clipboardReads, 1);
        expect(find.text(clipboard), findsOneWidget);
      });
    });

    testWidgets('a text too long to read is not cut short', (tester) async {
      await run(tester, () async {
        await tester.enterText(
          find.byKey(const ValueKey('scan-text')),
          'a' * 8001,
        );
        await tester.pump();
        expect(
          tester
              .widget<FilledButton>(
                find.byKey(const ValueKey('scan-read-text')),
              )
              .onPressed,
          isNull,
        );
        expect(find.textContaining('8001'), findsOneWidget);
      });
    });

    testWidgets('Photos and Text are two choices', (tester) async {
      await run(tester, () async {
        await tester.tap(find.text('Photos'));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('scan-pick')), findsOneWidget);
        await tester.tap(find.text('Text'));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('scan-text')), findsOneWidget);
      });
    });

    testWidgets(
      'an unmatched exercise offers close names; nothing is chosen for you',
      (tester) async {
        await run(tester, () async {
          await read(
            tester,
            'Kettlebell Barrel Curl\nSet 1: 16 kg x 5\n'
            'Kettlebell Barrel Curl\nSet 1: 16 kg x 10',
          );
          expect(
            find.text('New exercise: added to your library'),
            findsNWidgets(2),
          );
          expect(find.text('Choose another'), findsNWidgets(2));
          final chip = find.widgetWithText(ActionChip, 'Dumbbell Curl');
          expect(chip, findsNWidgets(2));
          await tester.tap(chip.first);
          await tester.pumpAndSettle();
          // Both blocks of the same exercise follow the one choice.
          expect(find.text('In your library'), findsNWidgets(2));
        });
      },
    );

    testWidgets('the review shows start and length, and both can be changed', (
      tester,
    ) async {
      await run(tester, () async {
        await read(tester, _fixture);
        expect(find.text('Started 23 Dec, 21:11'), findsOneWidget);
        expect(find.text('About 1 h 38 min'), findsOneWidget);
        expect(find.text('Ends 22:49'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('scan-length')));
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(const ValueKey('scan-minutes')), '8');
        await tester.tap(find.byKey(const ValueKey('scan-minutes-done')));
        await tester.pumpAndSettle();
        expect(find.text('8 min'), findsOneWidget);
        expect(find.text('Ends 21:19'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('scan-start')));
        await tester.pumpAndSettle();
        expect(find.byType(DatePickerDialog), findsOneWidget);
      });
    });

    testWidgets('known times are shown, not edited, and the page hands back '
        'the new workout', (tester) async {
      final before = await summary();
      await run(tester, window: windowOf(before), () async {
        // A page opened to fill one workout has no photo choice.
        expect(find.text('Photos'), findsNothing);
        await read(tester, _bench);
        expect(
          find.text('From Apple Health: 23 Dec, 17:55 – 19:00'),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('scan-start')), findsNothing);
        expect(find.byKey(const ValueKey('scan-when')), findsNothing);
        await tester.tap(find.byKey(const ValueKey('scan-log')));
        await tester.pumpAndSettle();
        expect(find.text('open'), findsOneWidget);
        expect(popped, (await sessions()).single.id);
        await tester.pump(const Duration(seconds: 8));
      });
    });
  });
}
