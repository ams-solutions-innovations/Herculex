import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/programs/data/programs_repository.dart';
import 'package:herculex/features/programs/domain/schedule_status.dart';
import 'package:herculex/features/programs/domain/scheduled_workout_row.dart';
import 'package:herculex/features/programs/domain/split_template.dart';
import 'package:herculex/features/programs/domain/workout_recurrence.dart';
import 'package:herculex/features/programs/presentation/views/training_blocks_view.dart';
import 'package:herculex/features/workouts/data/scheduled_workout_service.dart';
import 'package:herculex/features/workouts/data/templates_repository.dart';
import 'package:herculex/features/workouts/data/workouts_repository.dart';
import 'package:herculex/features/workouts/presentation/views/workouts_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
import '../../support/test_database.dart';
import '../workouts/support/exercise_history_seed.dart';

/// A Monday.
final _today = DateTime(2026, 6, 1, 9);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final clock = FakeClock(_today);
  late AppDatabase db;
  late SharedPreferences prefs;
  late ProgramsRepository repo;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    db = await openTestDatabase();
    repo = ProgramsRepository(db);
  });
  tearDown(() => db.close());

  Future<int> template(String name, {int exercises = 2}) async {
    final id = await db
        .into(db.workoutTemplates)
        .insert(WorkoutTemplatesCompanion.insert(name: name));
    for (var i = 0; i < exercises; i++) {
      await db
          .into(db.templateExercises)
          .insert(
            TemplateExercisesCompanion.insert(
              templateId: id,
              exerciseId: await seedExercise(db, name: '$name $i'),
              orderIndex: i,
              targetSets: const Value(3),
            ),
          );
    }
    return id;
  }

  Future<int> block() => repo.createProgramFromSplit(
    name: 'Test PPL',
    weeks: 4,
    plan: SplitTemplates.generate(type: SplitType.ppl, daysPerWeek: 3),
    startDate: _today,
    templateIdsBySlot: const {},
  );

  Future<List<ScheduledWorkoutRow>> own({int? programId}) async => [
    for (final row
        in await repo
            .watchScheduleRange(
              fromIso: '2026-06-01',
              toIso: '2026-12-31',
              programId: programId,
            )
            .first)
      if (row.schedule.isOwnWorkout) row,
  ];

  test('goes on one day, named after its template', () async {
    await repo.addOwnWorkout(templateId: await template('Bells'), date: _today);
    final row = (await own()).single;
    expect(row.dateIso, '2026-06-01');
    expect((row.title, row.exerciseCount), ('Bells', 2));
    expect(row.phaseLabel, 'Your own');
    // The server refuses a day without a block and without a plan of its own.
    expect(row.schedule.oneOffPlanJson, isNotNull);
  });

  test('repeats weekly and does not double a day it is already on', () async {
    final bells = await template('Bells');
    await repo.addOwnWorkout(templateId: bells, date: _today);
    await repo.addOwnWorkout(templateId: bells, date: _today, weeks: 4);
    expect((await own()).map((r) => r.dateIso), [
      '2026-06-01',
      '2026-06-08',
      '2026-06-15',
      '2026-06-22',
    ]);
  });

  test(
    'shows next to a block and survives rebuilding or deleting it',
    () async {
      final program = await block();
      await repo.addOwnWorkout(
        templateId: await template('Bells'),
        date: _today,
      );
      expect(await own(programId: program), hasLength(1));

      await repo.rematerializeProgram(program, today: _today);
      expect(await own(programId: program), hasLength(1));
      await repo.deleteProgram(program);
      expect(await own(), hasLength(1));
    },
  );

  test('starting it opens the template, finishing it closes the day', () async {
    await repo.addOwnWorkout(templateId: await template('Bells'), date: _today);
    final service = ScheduledWorkoutService(
      db,
      clock,
      repo,
      TemplatesRepository(db),
    );
    final planned = (await service.todaysWorkout())!;
    expect((planned.title, planned.exerciseCount), ('Bells', 2));

    final session = await service.startScheduledWorkoutById(
      planned.schedule.id,
    );
    expect(await db.select(db.workoutExercises).get(), hasLength(2));
    await WorkoutsRepository(db, clock).endSession(session);
    expect((await own()).single.status, ScheduleStatus.done);
  });

  test('another template renames it, a deleted one leaves the plan', () async {
    final bells = await template('Bells');
    final legs = await template('Legs', exercises: 3);
    await repo.addOwnWorkout(templateId: bells, date: _today);
    await repo.setScheduleTemplateOverride((await own()).single.id, legs);
    expect((await own()).single.title, 'Legs');

    await TemplatesRepository(db).deleteTemplate(legs);
    final rows = await repo
        .watchScheduleRange(fromIso: '2026-06-01', toIso: '2026-06-01')
        .first;
    expect((rows.single.title, rows.single.exerciseCount), ('Legs', 3));
  });

  test('knows the later ones of the same weekday only', () async {
    final bells = await template('Bells');
    await repo.addOwnWorkout(templateId: bells, date: _today, weeks: 3);
    await repo.addOwnWorkout(
      templateId: bells,
      date: _today.add(const Duration(days: 2)),
      weeks: 3,
    );
    final first = (await own()).first;
    expect((await repo.laterOwnWorkouts(first.id)).map((r) => r.dateIso), [
      '2026-06-08',
      '2026-06-15',
    ]);
  });

  test(
    'weekly intervals apply to all selected days with a shared time',
    () async {
      await repo.scheduleOwnWorkout(
        templateId: await template('Bells'),
        date: _today,
        startTimeMinutes: 1080,
        repeat: const WorkoutRecurrence(
          unit: WorkoutRepeatUnit.week,
          interval: 2,
          weekdays: {DateTime.monday, DateTime.friday},
          count: 4,
        ),
      );
      final rows = await own();
      expect(rows.map((row) => row.dateIso), [
        '2026-06-01',
        '2026-06-05',
        '2026-06-15',
        '2026-06-19',
      ]);
      expect(rows.map((row) => row.startTimeMinutes), everyElement(1080));
    },
  );

  test('an open series fills later calendars once and can be ended', () async {
    await repo.scheduleOwnWorkout(
      templateId: await template('Bells'),
      date: _today,
      repeat: const WorkoutRecurrence(unit: WorkoutRepeatUnit.week),
    );
    final first = (await own()).first;
    await repo.deleteScheduledWorkout(first.id);
    const farDate = '2027-01-04';
    Future<List<ScheduledWorkoutRow>> load([String date = farDate]) =>
        repo.watchScheduleRange(fromIso: date, toIso: date).first;
    final future = (await load()).single;
    expect((await load()).single.id, future.id);
    final pending = db.select(db.pendingSyncOps)
      ..where((t) => t.entityId.equals(future.schedule.syncUuid!));
    expect(await pending.get(), isEmpty);
    await repo.setScheduleStartTime(future.id, 600);
    expect(await pending.get(), hasLength(1));
    expect(await load(first.dateIso), isEmpty);
    expect(await repo.hasFollowingOwnOccurrence(future.schedule), isTrue);
    expect(
      await repo.endOwnWorkoutSeries(future.schedule),
      contains(future.id),
    );
    expect(await load(), isEmpty);
    expect(await load('2027-06-07'), isEmpty);
  });

  test('monthly dates skip shorter months and include the end date', () {
    final rule = WorkoutRecurrence(
      unit: WorkoutRepeatUnit.month,
      until: DateTime(2027, 5, 31),
    );
    expect(rule.dates(DateTime(2027, 1, 31)).map((date) => date.month), [
      1,
      3,
      5,
    ]);
    const yearly = WorkoutRecurrence(unit: WorkoutRepeatUnit.year, count: 2);
    expect(yearly.dates(DateTime(2028, 2, 29)).map((date) => date.year), [
      2028,
      2032,
    ]);
  });

  group('screen', () {
    Future<void> pump(
      WidgetTester tester, {
      DateTime? now,
      bool fromWorkouts = false,
    }) async {
      tester.view.physicalSize = const Size(420, 2600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            appDatabaseProvider.overrideWithValue(db),
            clockProvider.overrideWithValue(
              now == null ? clock : FakeClock(now),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.buildTheme(
              Brightness.light,
              AppColorTheme.classicBlue,
              HxDesign.ink,
            ),
            home: fromWorkouts
                ? const Scaffold(body: WorkoutsView())
                : const TrainingBlocksView(),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> unmount(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 10));
    }

    testWidgets('can plan the whole week even when opened on Friday', (
      tester,
    ) async {
      await template('Bells');
      await pump(tester, now: _today.add(const Duration(days: 4)));

      await tester.tap(find.byTooltip('Add a workout').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add a workout'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bells'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect((await own()).single.dateIso, '2026-06-01');
      expect(find.text('You put this here'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets(
      'Ink Workouts opens a custom schedule and shows it in the calendar',
      (tester) async {
        await template('Bells');
        await pump(tester, fromWorkouts: true);
        await tester.tap(find.text('Schedule workout'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Bells'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Start time'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Repeat'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Custom…'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Wed'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Ends'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('After a number of workouts'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Done'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();

        final rows = await own();
        expect(rows.map((row) => row.dateIso), [
          '2026-06-01',
          '2026-06-03',
          '2026-06-08',
          '2026-06-10',
        ]);
        expect(rows.map((row) => row.startTimeMinutes), everyElement(18 * 60));
        await tester.tap(find.text('Month'));
        await tester.pumpAndSettle();
        expect(find.text('June 2026'), findsOneWidget);
        await unmount(tester);
      },
    );

    for (final withBlock in [false, true]) {
      testWidgets(
        'adds a template every Monday, ${withBlock ? 'in' : 'without'} a block',
        (tester) async {
          if (withBlock) await block();
          await template('Bells');
          await pump(tester);

          await tester.tap(find.byTooltip('Add a workout').first);
          await tester.pumpAndSettle();
          await tester.tap(
            find.text(withBlock ? 'Add another workout' : 'Add a workout'),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text('Bells'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Repeat'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Every week'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Ends'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('After a number of workouts'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Done'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Save'));
          await tester.pumpAndSettle();

          expect(find.text('You put this here'), findsOneWidget);
          expect(await own(), hasLength(4));
          await unmount(tester);
        },
      );
    }

    testWidgets('deleting asks about the later weeks', (tester) async {
      await repo.addOwnWorkout(
        templateId: await template('Bells'),
        date: _today,
        weeks: 3,
      );
      await pump(tester);
      await tester.tap(find.byTooltip('Add a workout').first);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Delete'));
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('This and the next 2'));
      await tester.pumpAndSettle();

      expect(await own(), isEmpty);
      await unmount(tester);
    });
  });
}
