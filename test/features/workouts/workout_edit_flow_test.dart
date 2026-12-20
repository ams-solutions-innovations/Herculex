import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/components/hx_card.dart';
import 'package:herculex/features/workouts/application/workout_edit_controller.dart';
import 'package:herculex/features/workouts/data/workouts_repository.dart';
import 'package:herculex/features/workouts/domain/workout_edit_state.dart';
import 'package:herculex/features/workouts/presentation/views/workouts_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/test_database.dart';

/// Editing a finished workout, and changing a live workout's duration.
///
/// Both used to share one in-memory map, which caused three bugs guarded
/// here: a live workout with a changed duration could not be discarded (it
/// was mistaken for a reopened past workout and saved), a reopened workout
/// lost its original end time on an app restart, and a past workout could be
/// reopened behind a workout already in progress, where nothing could close
/// it again.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late SharedPreferences prefs;
  late WorkoutsRepository repo;

  setUp(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('com.example.herculex/wear'),
          (_) async => null,
        );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler(
          'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
          (_) async => const StandardMessageCodec().encodeMessage([null]),
        );
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    db = await openTestDatabase();
    repo = WorkoutsRepository(db, const SystemClock());
  });

  tearDown(() => db.close());

  Future<int> insertSession({required DateTime startedAt, DateTime? endedAt}) {
    return db
        .into(db.workoutSessions)
        .insert(
          WorkoutSessionsCompanion.insert(
            startedAt: startedAt,
            endedAt: Value(endedAt),
          ),
        );
  }

  Future<WorkoutSessionData?> sessionRow(int id) => (db.select(
    db.workoutSessions,
  )..where((t) => t.id.equals(id))).getSingleOrNull();

  group('WorkoutEditState', () {
    test('a picked end time wins over the reopened original', () {
      final original = DateTime(2026, 11, 20, 19);
      final picked = DateTime(2026, 11, 20, 18, 30);
      final state = WorkoutEditState(
        reopened: {1: original},
        endOverrides: {1: picked, 2: picked},
      );
      expect(state.fixedEndOf(1), picked);
      expect(state.isReopened(1), isTrue);
      // A live workout with a changed duration is not a reopened one.
      expect(state.isReopened(2), isFalse);
      expect(state.fixedEndOf(3), isNull);
    });

    test('survives an encode/decode round trip', () {
      final state = WorkoutEditState(
        reopened: {7: DateTime(2026, 11, 20, 19, 5)},
        endOverrides: {9: DateTime(2026, 11, 28, 8, 45)},
      );
      final decoded = WorkoutEditState.decode(state.encode());
      expect(decoded.reopened, state.reopened);
      expect(decoded.endOverrides, state.endOverrides);
    });

    test('a corrupt stored value decodes to empty, not a crash', () {
      expect(WorkoutEditState.decode('{nope').reopened, isEmpty);
      expect(WorkoutEditState.decode(null).endOverrides, isEmpty);
    });
  });

  test('a reopened workout keeps its original end across a restart', () {
    final original = DateTime(2026, 11, 20, 19);
    final first = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    first
        .read(workoutEditControllerProvider.notifier)
        .markReopened(4, original);
    first.dispose();

    // A fresh container is what a cold start looks like to Riverpod.
    final second = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(second.dispose);
    expect(second.read(workoutEditControllerProvider).reopened, {4: original});
  });

  group('reopenForEdit', () {
    test('reopens a finished session', () async {
      final id = await insertSession(
        startedAt: DateTime(2026, 11, 20, 18),
        endedAt: DateTime(2026, 11, 20, 19),
      );
      expect(await repo.reopenForEdit(id), isTrue);
      expect((await sessionRow(id))!.endedAt, isNull);

      await repo.closeReopenedSession(id, DateTime(2026, 11, 20, 19));
      expect((await sessionRow(id))!.endedAt, DateTime(2026, 11, 20, 19));
    });

    test('refuses while another workout is in progress', () async {
      await insertSession(startedAt: DateTime.now());
      final past = await insertSession(
        startedAt: DateTime(2026, 11, 20, 18),
        endedAt: DateTime(2026, 11, 20, 19),
      );
      expect(await repo.reopenForEdit(past), isFalse);
      expect(
        (await sessionRow(past))!.endedAt,
        DateTime(2026, 11, 20, 19),
        reason: 'a refused reopen must leave the workout finished',
      );
    });
  });

  group('closing the active workout', () {
    /// `pumpAndSettle` never settles: the elapsed readout ticks every second.
    Future<void> settle(WidgetTester tester, {int frames = 12}) async {
      for (var i = 0; i < frames; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 15)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    Future<void> pumpWorkouts(WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            appDatabaseProvider.overrideWithValue(db),
          ],
          child: const MaterialApp(home: Scaffold(body: WorkoutsView())),
        ),
      );
      await settle(tester);
    }

    Future<void> unmount(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 10));
    }

    testWidgets(
      'Cancel continues the workout and Keep ends it without deletion',
      (tester) async {
        final id = (await tester.runAsync(
          () => insertSession(
            startedAt: const SystemClock().now().subtract(
              const Duration(minutes: 30),
            ),
          ),
        ))!;
        await pumpWorkouts(tester);
        await tester.tap(find.byTooltip('Cancel workout'));
        await settle(tester);
        final card = find.widgetWithText(HxCard, 'Close active workout?');
        expect(card, findsOneWidget);
        await tester.tap(
          find.descendant(of: card, matching: find.text('Cancel')),
        );
        await settle(tester);
        expect(card, findsNothing);
        expect((await tester.runAsync(() => sessionRow(id)))!.endedAt, isNull);
        await tester.tap(find.byTooltip('Cancel workout'));
        await settle(tester);
        await tester.tap(find.text('Keep Workout'));
        await settle(tester);
        expect(
          (await tester.runAsync(() => sessionRow(id)))!.endedAt,
          isNotNull,
        );
        await unmount(tester);
      },
    );

    testWidgets('Discard deletes a live workout whose duration was changed', (
      tester,
    ) async {
      final startedAt = DateTime.now().subtract(const Duration(minutes: 30));
      final id = (await tester.runAsync(
        () => insertSession(startedAt: startedAt),
      ))!;
      await prefs.setString(
        WorkoutEditController.prefsKey,
        WorkoutEditState(
          endOverrides: {id: startedAt.add(const Duration(minutes: 50))},
        ).encode(),
      );

      await pumpWorkouts(tester);
      await tester.tap(find.byTooltip('Cancel workout'));
      await settle(tester);

      expect(find.text('Close active workout?'), findsOneWidget);
      await tester.tap(find.text('Discard Workout'));
      await settle(tester);

      expect(
        await tester.runAsync(() => sessionRow(id)),
        isNull,
        reason: 'a changed duration must not turn Discard into Save',
      );
      expect(
        WorkoutEditState.decode(
          prefs.getString(WorkoutEditController.prefsKey),
        ).endOverrides,
        isEmpty,
      );
      await unmount(tester);
    });

    testWidgets('Done restores a reopened workout to its original end', (
      tester,
    ) async {
      final startedAt = DateTime(2026, 11, 20, 18);
      final original = DateTime(2026, 11, 20, 19, 5);
      final id = (await tester.runAsync(
        () => insertSession(startedAt: startedAt),
      ))!;
      await prefs.setString(
        WorkoutEditController.prefsKey,
        WorkoutEditState(reopened: {id: original}).encode(),
      );

      await pumpWorkouts(tester);
      await tester.tap(find.byTooltip('Cancel workout'));
      await settle(tester);

      expect(find.text('Done editing?'), findsOneWidget);
      expect(find.textContaining('Discard'), findsNothing);
      await tester.tap(find.widgetWithText(FilledButton, 'Done'));
      await settle(tester);

      final row = await tester.runAsync(() => sessionRow(id));
      expect(row!.endedAt, original);
      expect(
        WorkoutEditState.decode(
          prefs.getString(WorkoutEditController.prefsKey),
        ).reopened,
        isEmpty,
      );
      await unmount(tester);
    });
  });
}
