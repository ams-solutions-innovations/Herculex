import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/core/notifications/in_app_notification_overlay.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/components/premium_button.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/dashboard/application/dashboard_providers.dart';
import 'package:herculex/features/programs/application/programs_providers.dart';
import 'package:herculex/features/programs/domain/schedule_status.dart';
import 'package:herculex/features/programs/domain/scheduled_workout_row.dart';
import 'package:herculex/features/programs/presentation/sheets/day_detail_sheet.dart';
import 'package:herculex/features/shell/main_scaffold.dart';
import 'package:herculex/features/workouts/data/planned_session_resolver.dart';
import 'package:herculex/features/workouts/data/scheduled_workout_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../support/card_harness.dart';
import '../support/go_router_test_harness.dart';
import '../support/test_database.dart';

class _FakeScheduledWorkoutService extends Fake
    implements ScheduledWorkoutService {
  int? lastStartedScheduleId;
  int startCalls = 0;
  PlannedSessionSnapshot? previewResult;

  @override
  Future<int> startScheduledWorkoutById(int scheduleId, {int? gymId}) async {
    lastStartedScheduleId = scheduleId;
    startCalls++;
    return 999;
  }

  @override
  Future<PlannedSessionSnapshot?> previewScheduledWorkout(
    int scheduleId,
  ) async {
    return previewResult ??
        const PlannedSessionSnapshot(name: 'Preview Upper Body', exercises: []);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  late AppDatabase db;
  late _FakeScheduledWorkoutService fakeService;

  final date = DateTime(2026, 9, 14);
  final iso = '2026-09-14';

  setUp(() async {
    db = await openTestDatabase();
    fakeService = _FakeScheduledWorkoutService();
  });

  tearDown(() => db.close());

  Future<ScheduledWorkoutRow> createTestRow({
    required int scheduleId,
    required String status,
    int? completedSessionId,
  }) async {
    final programId = await db
        .into(db.programs)
        .insert(ProgramsCompanion.insert(name: '4-Week Hypertrophy'));
    final weekId = await db
        .into(db.programWeeks)
        .insert(
          ProgramWeeksCompanion.insert(programId: programId, weekIndex: 0),
        );
    final dayId = await db
        .into(db.programDays)
        .insert(
          ProgramDaysCompanion.insert(
            programWeekId: weekId,
            dayOfWeek: 1,
            name: 'Upper Body A',
          ),
        );

    final program = await (db.select(
      db.programs,
    )..where((t) => t.id.equals(programId))).getSingle();
    final week = await (db.select(
      db.programWeeks,
    )..where((t) => t.id.equals(weekId))).getSingle();
    final day = await (db.select(
      db.programDays,
    )..where((t) => t.id.equals(dayId))).getSingle();

    return ScheduledWorkoutRow(
      schedule: ScheduledWorkoutData(
        id: scheduleId,
        programDayId: dayId,
        dateIso: iso,
        orderIndex: 0,
        occurrenceIndex: 0,
        status: status,
        completedSessionId: completedSessionId,
      ),
      day: day,
      week: week,
      program: program,
      exerciseCount: 4,
    );
  }

  testWidgets(
    'Tapping Start workout calls startScheduledWorkoutById and switches to Workouts tab (tab 2)',
    (tester) async {
      final row = await createTestRow(
        scheduleId: 101,
        status: ScheduleStatus.planned,
      );
      final range = ScheduleRange.week(date, programId: row.program!.id);

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          scheduledWorkoutServiceProvider.overrideWithValue(fakeService),
          scheduleByDateProvider(range).overrideWith(
            (ref) => Stream.value({
              iso: [row],
            }),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            builder: (context, child) => InAppNotificationHost(child: child!),
            home: Scaffold(
              body: DayDetailSheet(date: date, programId: row.program!.id),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Start workout'), findsOneWidget);
      expect(find.byType(PremiumButton), findsOneWidget);

      await tester.tap(find.text('Start workout'));
      await tester.pumpAndSettle();

      expect(fakeService.lastStartedScheduleId, 101);
      expect(fakeService.startCalls, 1);
      expect(container.read(mainTabIndexProvider), MainTab.train.index);
    },
  );

  testWidgets(
    'Tapping Resume workout calls startScheduledWorkoutById and switches to Workouts tab (tab 2)',
    (tester) async {
      final row = await createTestRow(
        scheduleId: 202,
        status: ScheduleStatus.inProgress,
      );
      final range = ScheduleRange.week(date, programId: row.program!.id);

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          scheduledWorkoutServiceProvider.overrideWithValue(fakeService),
          scheduleByDateProvider(range).overrideWith(
            (ref) => Stream.value({
              iso: [row],
            }),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            builder: (context, child) => InAppNotificationHost(child: child!),
            home: Scaffold(
              body: DayDetailSheet(date: date, programId: row.program!.id),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Resume workout'), findsOneWidget);

      await tester.tap(find.text('Resume workout'));
      await tester.pumpAndSettle();

      expect(fakeService.lastStartedScheduleId, 202);
      expect(fakeService.startCalls, 1);
      expect(container.read(mainTabIndexProvider), MainTab.train.index);
    },
  );

  testWidgets(
    'Tapping View workout pushes the planned workout preview route and creates no sessions',
    (tester) async {
      final row = await createTestRow(
        scheduleId: 303,
        status: ScheduleStatus.planned,
      );
      final range = ScheduleRange.week(date, programId: row.program!.id);

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          scheduledWorkoutServiceProvider.overrideWithValue(fakeService),
          scheduleByDateProvider(range).overrideWith(
            (ref) => Stream.value({
              iso: [row],
            }),
          ),
        ],
      );
      addTearDown(container.dispose);

      // DayDetailSheet is only ever shown as a modal (`HxSheet.show`, which
      // pushes an imperative `ModalBottomSheetRoute` on the Navigator,
      // separate from GoRouter's declarative route stack) — mirror that here
      // rather than pumping it as the harness's page-level `home`, so
      // `_viewWorkout`'s `Navigator.of(context).pop()` pops the modal, not
      // GoRouter's only remaining route.
      final harness = GoRouterTestHarness(
        home: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => DayDetailSheet.show(
                context,
                date: date,
                programId: row.program!.id,
              ),
              child: const Text('Open'),
            ),
          ),
        ),
        stubRoutes: {
          AppRoutes.plannedWorkoutPreview: (context, state) => StubRouteScreen(
            label: 'PlannedWorkoutPreview',
            value: state.pathParameters['id'],
          ),
        },
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: harness.app),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('View workout'), findsOneWidget);

      await tester.tap(find.text('View workout'));
      await tester.pumpAndSettle();

      expect(find.text('PlannedWorkoutPreview:303'), findsOneWidget);
      expect(fakeService.startCalls, 0);
    },
  );

  Future<void> pumpAndOpenDayDetail(
    WidgetTester tester, {
    required ProviderContainer container,
    required GoRouterTestHarness harness,
  }) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: harness.app),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  GoRouterTestHarness harnessFor({required int? programId}) {
    return GoRouterTestHarness(
      home: (context) => Scaffold(
        body: Center(
          child: ElevatedButton(
            onPressed: () =>
                DayDetailSheet.show(context, date: date, programId: programId),
            child: const Text('Open'),
          ),
        ),
      ),
      stubRoutes: {
        AppRoutes.workoutHistory: (context, state) => StubRouteScreen(
          label: 'WorkoutHistory',
          value: state.pathParameters['id'],
        ),
        AppRoutes.plannedWorkoutPreview: (context, state) => StubRouteScreen(
          label: 'PlannedWorkoutPreview',
          value: state.pathParameters['id'],
        ),
      },
    );
  }

  testWidgets(
    'Tapping View workout on a done row pushes WorkoutHistoryView(sessionId: completedSessionId)',
    (tester) async {
      final row = await createTestRow(
        scheduleId: 404,
        status: ScheduleStatus.done,
        completedSessionId: 555,
      );
      final range = ScheduleRange.week(date, programId: row.program!.id);

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          scheduledWorkoutServiceProvider.overrideWithValue(fakeService),
          scheduleByDateProvider(range).overrideWith(
            (ref) => Stream.value({
              iso: [row],
            }),
          ),
        ],
      );
      addTearDown(container.dispose);

      final harness = harnessFor(programId: row.program!.id);

      await pumpAndOpenDayDetail(
        tester,
        container: container,
        harness: harness,
      );

      expect(find.text('View workout'), findsOneWidget);

      await tester.tap(find.text('View workout'));
      await tester.pumpAndSettle();

      expect(find.text('WorkoutHistory:555'), findsOneWidget);
    },
  );

  testWidgets(
    'Tapping View workout on an in-progress row pushes the same WorkoutHistoryView route (D-07)',
    (tester) async {
      final row = await createTestRow(
        scheduleId: 505,
        status: ScheduleStatus.inProgress,
        completedSessionId: 666,
      );
      final range = ScheduleRange.week(date, programId: row.program!.id);

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          scheduledWorkoutServiceProvider.overrideWithValue(fakeService),
          scheduleByDateProvider(range).overrideWith(
            (ref) => Stream.value({
              iso: [row],
            }),
          ),
        ],
      );
      addTearDown(container.dispose);

      final harness = harnessFor(programId: row.program!.id);

      await pumpAndOpenDayDetail(
        tester,
        container: container,
        harness: harness,
      );

      expect(find.text('View workout'), findsOneWidget);

      await tester.tap(find.text('View workout'));
      await tester.pumpAndSettle();

      expect(find.text('WorkoutHistory:666'), findsOneWidget);
    },
  );

  testWidgets(
    'Tapping View workout on a done row with null completedSessionId shows the '
    '"no longer exists" notice and does not navigate',
    (tester) async {
      final row = await createTestRow(
        scheduleId: 606,
        status: ScheduleStatus.done,
      );
      final range = ScheduleRange.week(date, programId: row.program!.id);

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          scheduledWorkoutServiceProvider.overrideWithValue(fakeService),
          scheduleByDateProvider(range).overrideWith(
            (ref) => Stream.value({
              iso: [row],
            }),
          ),
        ],
      );
      addTearDown(container.dispose);

      final harness = harnessFor(programId: row.program!.id);

      await pumpAndOpenDayDetail(
        tester,
        container: container,
        harness: harness,
      );

      expect(find.text('View workout'), findsOneWidget);

      await tester.tap(find.text('View workout'));
      await tester.pumpAndSettle();

      expect(
        find.text('This scheduled workout no longer exists.'),
        findsOneWidget,
      );
      expect(find.textContaining('WorkoutHistory:'), findsNothing);
      expect(find.textContaining('PlannedWorkoutPreview:'), findsNothing);
      // Let the notice run its course: this test owns its ProviderContainer,
      // so nothing else would cancel the pill's auto-dismiss timer.
      await tester.pump(const Duration(seconds: 8));
      await tester.pump(const Duration(seconds: 1));
    },
  );

  testWidgets(
    'Renders compact exercise count summary rather than full exercise list',
    (tester) async {
      final row = await createTestRow(
        scheduleId: 707,
        status: ScheduleStatus.planned,
      );
      final range = ScheduleRange.week(date, programId: row.program!.id);

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          scheduledWorkoutServiceProvider.overrideWithValue(fakeService),
          scheduleByDateProvider(range).overrideWith(
            (ref) => Stream.value({
              iso: [row],
            }),
          ),
        ],
      );
      addTearDown(container.dispose);

      final harness = harnessFor(programId: row.program!.id);

      await pumpAndOpenDayDetail(
        tester,
        container: container,
        harness: harness,
      );

      expect(find.text('4 exercises planned'), findsOneWidget);
      expect(find.text('View workout'), findsOneWidget);
    },
  );

  testWidgets('On the web the day sheet offers no way to start the workout', (
    tester,
  ) async {
    final row = await createTestRow(
      scheduleId: 303,
      status: ScheduleStatus.planned,
    );
    final range = ScheduleRange.week(date, programId: row.program!.id);

    final container = ProviderContainer(
      overrides: [
        platformCapabilitiesProvider.overrideWithValue(
          const PlatformCapabilities.web(),
        ),
        appDatabaseProvider.overrideWithValue(db),
        scheduledWorkoutServiceProvider.overrideWithValue(fakeService),
        scheduleByDateProvider(range).overrideWith(
          (ref) => Stream.value({
            iso: [row],
          }),
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          builder: (context, child) => InAppNotificationHost(child: child!),
          home: Scaffold(
            body: DayDetailSheet(date: date, programId: row.program!.id),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Start workout'), findsNothing);
    expect(find.text('Resume workout'), findsNothing);
    expect(find.byType(PremiumButton), findsNothing);
    // Planning stays: the workout can still be looked at and rearranged.
    expect(find.text('View workout'), findsOneWidget);
    expect(fakeService.startCalls, 0);
  });

  for (final design in [HxDesign.sage, HxDesign.standard]) {
    testWidgets('an empty session is readable, $design', (tester) async {
      final (oldBrightness, oldDesign) = (
        AppColors.brightness,
        AppColors.design,
      );
      AppColors.brightness = Brightness.light;
      AppColors.design = design;
      addTearDown(() {
        AppColors.brightness = oldBrightness;
        AppColors.design = oldDesign;
      });
      final full = await createTestRow(
        scheduleId: 303,
        status: ScheduleStatus.planned,
      );
      final row = ScheduledWorkoutRow(
        schedule: full.schedule,
        day: full.day,
        week: full.week,
        program: full.program,
      );
      final range = ScheduleRange.week(date, programId: row.program!.id);

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          scheduledWorkoutServiceProvider.overrideWithValue(fakeService),
          scheduleByDateProvider(range).overrideWith(
            (ref) => Stream.value({
              iso: [row],
            }),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.buildTheme(
              Brightness.light,
              AppColorTheme.classicBlue,
              design,
            ),
            home: Scaffold(
              body: DayDetailSheet(date: date, programId: row.program!.id),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final want = design == HxDesign.sage
          ? paletteOf(design, Brightness.light).secondary
          : AppColors.tertiary;
      final note = find.text(
        'No exercises yet — attach a template to fill this session.',
      );
      expect(tester.widget<Text>(note).style!.color, want);
      expect(
        tester.widget<Icon>(find.byIcon(Icons.error_outline_rounded)).color,
        want,
      );
    });
  }
}
