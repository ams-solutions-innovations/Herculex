import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart'
    show appDatabaseProvider, sharedPreferencesProvider;
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/fasting/application/fasting_providers.dart';
import 'package:herculex/features/fasting/data/fasting_notification_scheduler.dart';
import 'package:herculex/features/fasting/data/fasting_repository.dart';
import 'package:herculex/features/fasting/presentation/end_fast_dialog.dart';
import 'package:herculex/features/fasting/presentation/widgets/fasting_history.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/test_database.dart';

class _FixedClock implements Clock {
  DateTime time;
  _FixedClock(this.time);
  @override
  DateTime now() => time;
}

class _MockNotificationScheduler implements FastingNotificationScheduler {
  bool cancelled = false;
  DateTime? scheduled;

  @override
  Future<void> cancelFastingGoal() async {
    cancelled = true;
  }

  @override
  Future<void> scheduleFastingGoal(
    DateTime targetTime, {
    String planName = 'Fasting',
    bool enabled = true,
  }) async {
    scheduled = enabled ? targetTime : null;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late _FixedClock clock;
  late FastingRepository repo;
  late _MockNotificationScheduler mockScheduler;

  setUp(() async {
    db = await openTestDatabase();
    clock = _FixedClock(DateTime(2026, 8, 14, 12, 0, 0));
    repo = FastingRepository(db, clock);
    mockScheduler = _MockNotificationScheduler();
  });

  tearDown(() async {
    await db.close();
  });

  Widget buildTestApp({Widget? body}) {
    return ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(clock),
        fastingRepositoryProvider.overrideWithValue(repo),
        fastingNotificationSchedulerProvider.overrideWithValue(mockScheduler),
      ],
      child: MaterialApp(
        home: Scaffold(
          body:
              body ??
              Consumer(
                builder: (context, ref, child) {
                  return ElevatedButton(
                    onPressed: () => confirmEndFast(context, ref),
                    child: const Text('TRIGGER'),
                  );
                },
              ),
        ),
      ),
    );
  }

  testWidgets(
    'confirmEndFast dialog shows Save, Continue, and Discard options',
    (tester) async {
      await repo.startSession(16 * 3600);

      await tester.pumpWidget(buildTestApp());
      await tester.tap(find.text('TRIGGER'));
      await tester.pumpAndSettle();

      expect(find.text('End Fast'), findsOneWidget);
      expect(find.text('Save'), findsOneWidget);
      expect(find.text('Continue'), findsOneWidget);
      expect(find.text('Discard'), findsOneWidget);
    },
  );

  testWidgets('Tapping Save ends fast session and cancels notifications', (
    tester,
  ) async {
    await repo.startSession(16 * 3600);

    clock.time = clock.time.add(const Duration(hours: 1));
    await tester.pumpWidget(buildTestApp());
    await tester.tap(find.text('TRIGGER'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(mockScheduler.cancelled, isTrue);

    final active = await repo.activeSession();
    expect(active, isNull);

    final history = await repo.history();
    expect(history, hasLength(1));
    expect(history.first.completed, isTrue);
    expect(history.first.endedAt, clock.now());
  });

  Future<void> pickDay(WidgetTester tester, String row, int day) async {
    await tester.tap(find.text(row));
    await tester.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsOneWidget);
    await tester.tap(find.text('$day'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.byType(TimePickerDialog), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
  }

  testWidgets('a backdated finish validates before cancelling the goal', (
    tester,
  ) async {
    await repo.startSession(
      16 * 3600,
      customStartTime: DateTime(2026, 8, 13, 8),
    );
    await tester.pumpWidget(buildTestApp());
    await tester.tap(find.text('TRIGGER'));
    await tester.pumpAndSettle();

    await pickDay(tester, 'Ended at', 12);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('The end must be after the start.'), findsOneWidget);
    expect(mockScheduler.cancelled, isFalse);
    expect(await repo.activeSession(), isNotNull);

    await pickDay(tester, 'Ended at', 13);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(mockScheduler.cancelled, isTrue);
    expect((await repo.history()).single.endedAt, DateTime(2026, 8, 13, 12));
  });

  testWidgets('editing history refreshes both times and the duration', (
    tester,
  ) async {
    await repo.insertCompletedSession(
      startedAt: DateTime(2026, 8, 13, 8),
      endedAt: DateTime(2026, 8, 14, 10),
      targetSeconds: 16 * 3600,
    );
    await tester.pumpWidget(buildTestApp(body: const FastingHistory()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('26 hrs 0 min fast'));
    await tester.pumpAndSettle();
    await pickDay(tester, 'Ended', 13);
    expect(find.text('2h 0m'), findsOneWidget);
    expect(mockScheduler.cancelled, isTrue);
    await pickDay(tester, 'Started', 12);
    expect(find.text('26h 0m'), findsOneWidget);
    final fast = (await repo.history()).single;
    expect(fast.startedAt, DateTime(2026, 8, 12, 8));
    expect(fast.endedAt, DateTime(2026, 8, 13, 10));
    // Drift defers closing the history stream until the next event loop.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  });

  test(
    'refresh keeps another running fast’s reminder after history changes',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [
          clockProvider.overrideWithValue(clock),
          sharedPreferencesProvider.overrideWithValue(prefs),
          fastingRepositoryProvider.overrideWithValue(repo),
          fastingNotificationSchedulerProvider.overrideWithValue(mockScheduler),
        ],
      );
      addTearDown(container.dispose);
      final id = await repo.insertCompletedSession(
        startedAt: DateTime(2026, 8, 13, 20),
        endedAt: DateTime(2026, 8, 14, 8),
        targetSeconds: 12 * 3600,
      );
      await repo.startSession(16 * 3600);
      await repo.updateSessionTimes(id, endedAt: DateTime(2026, 8, 14, 9));
      await container.read(refreshFastingGoalProvider)();
      expect(mockScheduler.cancelled, isFalse);
      expect(mockScheduler.scheduled, DateTime(2026, 8, 15, 4));
    },
  );

  testWidgets('Tapping Continue leaves fast running and dismisses dialog', (
    tester,
  ) async {
    final id = await repo.startSession(16 * 3600);

    await tester.pumpWidget(buildTestApp());
    await tester.tap(find.text('TRIGGER'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(find.text('End Fast'), findsNothing);

    final active = await repo.activeSession();
    expect(active, isNotNull);
    expect(active!.id, id);
  });

  testWidgets(
    'Tapping Discard deletes fast session and cancels notifications',
    (tester) async {
      await repo.startSession(16 * 3600);

      await tester.pumpWidget(buildTestApp());
      await tester.tap(find.text('TRIGGER'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();

      expect(mockScheduler.cancelled, isTrue);

      final active = await repo.activeSession();
      expect(active, isNull);

      final history = await repo.history();
      expect(history, isEmpty);
    },
  );
}
