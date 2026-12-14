// The upper-day swap against a real schedule: content read, rows moved, and
// nothing written when the schedule changed after the list was shown.

import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/programs/data/programs_repository.dart';
import 'package:herculex/features/programs/domain/day_swap_planner.dart';
import 'package:herculex/features/programs/domain/schedule_status.dart';
import 'package:herculex/features/programs/domain/split_template.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/test_database.dart';

final _today = DateTime(2026, 12, 14); // Monday

String _iso(int days) =>
    _today.addDays(days).toIso8601String().substring(0, 10);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late ProgramsRepository repo;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = await openTestDatabase();
    repo = ProgramsRepository(db);
  });
  tearDown(() => db.close());

  Future<int> template(String name, List<String> muscles) async {
    final id = await db
        .into(db.workoutTemplates)
        .insert(WorkoutTemplatesCompanion.insert(name: name));
    for (var i = 0; i < muscles.length; i++) {
      final exercise = await db
          .into(db.exerciseCatalog)
          .insert(
            ExerciseCatalogCompanion.insert(
              name: '$name $i',
              primaryMuscle: muscles[i],
              equipment: 'Barbell',
              mechanics: 'compound',
              force: 'push',
              plane: 'horizontal',
            ),
          );
      await db
          .into(db.templateExercises)
          .insert(
            TemplateExercisesCompanion.insert(
              templateId: id,
              exerciseId: exercise,
              orderIndex: i,
            ),
          );
    }
    return id;
  }

  Future<int> session(
    int day,
    int templateId, {
    String status = ScheduleStatus.planned,
  }) => db
      .into(db.scheduledWorkouts)
      .insert(
        ScheduledWorkoutsCompanion.insert(
          dateIso: _iso(day),
          templateIdOverride: Value(templateId),
          status: Value(status),
        ),
      );

  Future<Map<int, String>> days() async => {
    for (final r in await db.select(db.scheduledWorkouts).get())
      r.id: '${r.dateIso} ${r.status} ${r.orderIndex}',
  };

  /// Legs today, Pull tomorrow, then Upper.
  Future<(int, int, int)> exampleWeek() async => (
    await session(0, await template('Legs', ['Quads', 'Hamstrings'])),
    await session(1, await template('Pull', ['Back', 'Biceps'])),
    await session(2, await template('Top', ['Chest', 'Back'])),
  );

  test(
    'reads the upper day off the exercises and applies every move',
    () async {
      final (legs, pull, upper) = await exampleWeek();

      final plan = await repo.readUpperDaySwap(_today);
      expect([for (final m in plan!.moves) m.id], [upper, legs, pull]);

      expect(await repo.applyUpperDaySwap(plan, today: _today), isTrue);
      expect(await days(), {
        upper: '${_iso(0)} moved 0',
        legs: '${_iso(1)} moved 0',
        pull: '${_iso(2)} moved 0',
      });
    },
  );

  test('reading writes nothing', () async {
    await exampleWeek();
    final before = await days();

    await repo.readUpperDaySwap(_today);

    expect(await days(), before);
  });

  test('writes nothing when the schedule changed since the list', () async {
    await exampleWeek();
    final plan = await repo.readUpperDaySwap(_today);
    await session(1, await template('Arms', ['Biceps']));
    final before = await days();

    expect(await repo.applyUpperDaySwap(plan!, today: _today), isFalse);
    expect(await days(), before);
  });

  test('a finished session stays where it is', () async {
    final legs = await session(0, await template('Legs', ['Quads']));
    final done = await session(
      1,
      await template('Push', ['Chest']),
      status: ScheduleStatus.done,
    );
    final upper = await session(3, await template('Top', ['Chest', 'Lats']));

    final plan = await repo.readUpperDaySwap(_today);
    await repo.applyUpperDaySwap(plan!, today: _today);

    expect(await days(), {
      upper: '${_iso(0)} moved 0',
      done: '${_iso(1)} done 0',
      legs: '${_iso(2)} moved 0',
    });
  });

  test('looks past an upper day that will not happen', () async {
    await session(0, await template('Legs', ['Quads']));
    await session(
      1,
      await template('Old', ['Chest', 'Back']),
      status: ScheduleStatus.skipped,
    );
    final upper = await session(3, await template('Top', ['Chest', 'Back']));

    final plan = await repo.readUpperDaySwap(_today);

    expect(plan!.moves.first.id, upper);
  });

  test('a vacation range is stepped over', () async {
    await session(0, await template('Legs', ['Quads']));
    await session(4, await template('Top', ['Chest', 'Back']));
    await repo.addExternalEvent(
      from: _today.addDays(1),
      to: _today.addDays(2),
      type: 'vacation',
    );

    final plan = await repo.readUpperDaySwap(_today);

    expect(plan!.moves.last.to, _today.addDays(3));
    expect(plan.restDayUsed, _today.addDays(3));
  });

  test('a materialized upper/lower block is read by its day names', () async {
    await repo.createProgramFromSplit(
      name: 'UL',
      weeks: 2,
      plan: SplitTemplates.generate(
        type: SplitType.upperLower,
        daysPerWeek: 4,
        mode: ScheduleMode.weekly,
      ),
      startDate: _today,
      templateIdsBySlot: const {},
      activate: true,
    );
    final rows = await (db.select(
      db.scheduledWorkouts,
    )..orderBy([(t) => OrderingTerm(expression: t.dateIso)])).get();
    // Upper today, so nothing to swap; from the lower day there is.
    expect(await repo.readUpperDaySwap(_today), isNull);
    final lowerDay = DateTime.parse(rows[1].dateIso);

    final plan = await repo.readUpperDaySwap(lowerDay);

    expect(plan, isA<DaySwapPlan>());
    expect(plan!.moves.first.title, 'Upper');
    expect(plan.moves.first.to, lowerDay);
  });
}
