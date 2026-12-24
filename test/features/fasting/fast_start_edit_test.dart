import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/notifications/in_app_notification_controller.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/fasting/application/fasting_providers.dart';
import 'package:herculex/features/fasting/data/fasting_notification_scheduler.dart';
import 'package:herculex/features/fasting/data/fasting_repository.dart';
import 'package:herculex/features/fasting/presentation/fasting_view.dart';
import 'package:herculex/features/fasting/presentation/widgets/active_fast_panel.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
import '../../support/test_database.dart';

class _Scheduler implements FastingNotificationScheduler {
  bool cancelled = false;
  DateTime? scheduled;

  @override
  Future<void> cancelFastingGoal() async {
    cancelled = true;
    scheduled = null;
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
  late AppDatabase db;
  late FakeClock clock;
  late FastingRepository repo;
  late _Scheduler scheduler;

  setUp(() async {
    db = await openTestDatabase();
    clock = FakeClock(DateTime(2026, 12, 23, 10));
    repo = FastingRepository(db, clock);
    scheduler = _Scheduler();
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 15)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> run(
    WidgetTester tester,
    Widget home,
    Future<void> Function(ProviderContainer container) check,
  ) async {
    tester.view.physicalSize = const Size(2100, 4200);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        appDatabaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(clock),
        fastingRepositoryProvider.overrideWithValue(repo),
        fastingNotificationSchedulerProvider.overrideWithValue(scheduler),
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(home: home),
      ),
    );
    try {
      await settle(tester);
      await check(container);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));
      container.dispose();
      await tester.pump(const Duration(seconds: 8));
      await tester.runAsync(db.close);
    }
  }

  /// The running-fast panel, as the fasting page shows it.
  Widget panel() => Scaffold(
    body: SingleChildScrollView(
      child: Consumer(
        builder: (context, ref, _) {
          final active = ref.watch(activeFastingSessionProvider).valueOrNull;
          return active == null
              ? const SizedBox.shrink()
              : ActiveFastPanel(active: active);
        },
      ),
    ),
  );

  Future<void> pickDate(WidgetTester tester, int day) async {
    expect(find.byType(DatePickerDialog), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(DatePickerDialog),
        matching: find.text('$day'),
      ),
    );
    await tester.tap(find.text('OK'));
    await settle(tester);
  }

  Future<void> pickTime(WidgetTester tester, int hour, int minute) async {
    expect(find.byType(TimePickerDialog), findsOneWidget);
    Navigator.of(
      tester.element(find.byType(TimePickerDialog)),
    ).pop(TimeOfDay(hour: hour, minute: minute));
    await settle(tester);
  }

  String? notice(ProviderContainer c) =>
      c.read(inAppNotificationControllerProvider).current?.value;

  testWidgets('running fast: date and time are both asked and saved', (
    tester,
  ) async {
    await repo.startSession(
      16 * 3600,
      customStartTime: DateTime(2026, 12, 22, 23),
    );
    await run(tester, panel(), (_) async {
      await tester.tap(find.text('STARTED'));
      await settle(tester);
      await pickDate(tester, 23);
      await pickTime(tester, 0, 30);

      expect(
        (await repo.activeSession())!.startedAt,
        DateTime(2026, 12, 23, 0, 30),
      );
      // The goal reminder moves with the start.
      expect(scheduler.scheduled, DateTime(2026, 12, 23, 16, 30));
    });
  });

  testWidgets('the goal reminder is cancelled if the goal is already past', (
    tester,
  ) async {
    await repo.startSession(
      16 * 3600,
      customStartTime: DateTime(2026, 12, 22, 23),
    );
    await run(tester, panel(), (_) async {
      await tester.tap(find.text('STARTED'));
      await settle(tester);
      await pickDate(tester, 22);
      await pickTime(tester, 10, 0);

      expect(
        (await repo.activeSession())!.startedAt,
        DateTime(2026, 12, 22, 10),
      );
      expect(scheduler.cancelled, isTrue);
      expect(scheduler.scheduled, isNull);
    });
  });

  testWidgets('a time later today is refused and says why', (tester) async {
    await repo.startSession(
      16 * 3600,
      customStartTime: DateTime(2026, 12, 22, 23),
    );
    await run(tester, panel(), (container) async {
      await tester.tap(find.text('STARTED'));
      await settle(tester);
      await pickDate(tester, 23);
      await pickTime(tester, 14, 0);

      expect(
        (await repo.activeSession())!.startedAt,
        DateTime(2026, 12, 22, 23),
      );
      expect(notice(container), 'The start cannot be in the future.');
    });
  });

  testWidgets('closing either picker changes nothing', (tester) async {
    await repo.startSession(
      16 * 3600,
      customStartTime: DateTime(2026, 12, 22, 23),
    );
    await run(tester, panel(), (_) async {
      await tester.tap(find.text('STARTED'));
      await settle(tester);
      await tester.tap(find.text('Cancel'));
      await settle(tester);
      expect(find.byType(TimePickerDialog), findsNothing);

      await tester.tap(find.text('STARTED'));
      await settle(tester);
      await pickDate(tester, 23);
      await tester.tap(find.text('Cancel'));
      await settle(tester);

      expect(
        (await repo.activeSession())!.startedAt,
        DateTime(2026, 12, 22, 23),
      );
      expect(scheduler.scheduled, isNull);
      expect(scheduler.cancelled, isFalse);
    });
  });

  testWidgets('new fast: a start two days ago can be chosen', (tester) async {
    await run(tester, const FastingView(), (_) async {
      await tester.ensureVisible(find.text('Start time:'));
      await tester.tap(find.text('Start time:'));
      await settle(tester);
      await pickDate(tester, 21);
      await pickTime(tester, 20, 15);
      expect(find.textContaining('(Dec 21)'), findsOneWidget);

      await tester.tap(find.text('START FAST NOW'));
      await settle(tester);

      expect(
        (await repo.activeSession())!.startedAt,
        DateTime(2026, 12, 21, 20, 15),
      );
    });
  });

  testWidgets('new fast: a start inside an earlier fast is not taken', (
    tester,
  ) async {
    await repo.insertCompletedSession(
      startedAt: DateTime(2026, 12, 21, 20),
      endedAt: DateTime(2026, 12, 22, 12),
      targetSeconds: 16 * 3600,
    );
    await run(tester, const FastingView(), (container) async {
      await tester.ensureVisible(find.text('Start time:'));
      await tester.tap(find.text('Start time:'));
      await settle(tester);
      await pickDate(tester, 22);
      await pickTime(tester, 8, 0);

      expect(notice(container), 'These times overlap another fast.');
      expect(find.text('Now'), findsOneWidget);
    });
  });

  test('a start in the future is refused', () async {
    final id = await repo.startSession(16 * 3600);
    await expectLater(
      repo.updateSessionStartTime(id, DateTime(2026, 12, 23, 10, 1)),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          'The start cannot be in the future.',
        ),
      ),
    );
    expect((await repo.activeSession())!.startedAt, clock.now());
    await db.close();
  });

  test('a start inside an earlier fast is refused', () async {
    await repo.insertCompletedSession(
      startedAt: DateTime(2026, 12, 21, 20),
      endedAt: DateTime(2026, 12, 22, 12),
      targetSeconds: 16 * 3600,
    );
    final id = await repo.startSession(16 * 3600);
    await expectLater(
      repo.updateSessionStartTime(id, DateTime(2026, 12, 22, 11)),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          'These times overlap another fast.',
        ),
      ),
    );
    // Touching the earlier end is allowed.
    await repo.updateSessionStartTime(id, DateTime(2026, 12, 22, 12));
    expect((await repo.activeSession())!.startedAt, DateTime(2026, 12, 22, 12));
    await db.close();
  });
}
