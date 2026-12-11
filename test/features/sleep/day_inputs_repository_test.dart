import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/fasting/data/fasting_repository.dart';
import 'package:herculex/features/health/data/cycle_repository.dart';
import 'package:herculex/features/nutrition/data/nutrition_repository.dart';
import 'package:herculex/features/nutrition/data/openfoodfacts_client.dart';
import 'package:herculex/features/sleep/data/day_inputs_repository.dart';
import 'package:herculex/features/sleep/data/sleep_repository.dart';
import 'package:herculex/features/sleep/data/sleep_tags_repository.dart';
import 'package:herculex/features/sleep/domain/intelligence/day_exposure.dart';
import 'package:herculex/features/sleep/domain/sleep_tag.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
import '../../support/test_database.dart';

void main() {
  late AppDatabase db;
  late SleepTagsRepository tags;
  late FastingRepository fasting;
  late CycleRepository cycle;
  late DayInputsRepository repo;
  final clock = FakeClock(DateTime(2026, 12, 9, 12));

  // The night of 2026-12-09 follows the day of 2026-12-08.
  const night = '2026-12-09';
  const day = '2026-12-08';
  final bed = DateTime(2026, 12, 8, 23);

  setUp(() async {
    db = await openTestDatabase();
    SharedPreferences.setMockInitialValues({});
    tags = SleepTagsRepository(await SharedPreferences.getInstance());
    // Entries are snapshots of a recipe, so one has to exist.
    await db.into(db.recipes).insert(RecipesCompanion.insert(name: 'Test'));
    fasting = FastingRepository(db, clock);
    cycle = CycleRepository(db);
    repo = DayInputsRepository(
      db: db,
      nutrition: NutritionRepository(db, OpenFoodFactsClient(), clock),
      fasting: fasting,
      sleep: SleepRepository(db, clock, tags: tags),
      cycle: cycle,
      tags: tags,
    );
  });
  tearDown(() async {
    tags.dispose();
    await db.close();
  });

  Future<DayInputs> inputs({DateTime? bedtime}) async => (await repo.forNights(
    [night],
    bedtimes: {night: bedtime ?? bed},
  ))[night]!;

  Future<void> food({
    String dateIso = day,
    required String meal,
    DateTime? eatenAt,
    double kcal = 0,
    double carbs = 0,
    double fat = 0,
    double sodium = 0,
    double? caffeine,
    String name = 'Thing',
  }) => db
      .into(db.foodEntries)
      .insert(
        FoodEntriesCompanion.insert(
          dateIso: dateIso,
          meal: meal,
          recipeId: const Value(1),
          eatenAt: Value(eatenAt),
          snapshotBasis: const Value('recipe'),
          snapshotName: Value(name),
          snapshotKcal: Value(kcal),
          snapshotCarbsG: Value(carbs),
          snapshotFatG: Value(fat),
          snapshotSodiumMg: Value(sodium),
          snapshotMicrosJson: Value(
            caffeine == null ? null : '{"caffeine": $caffeine}',
          ),
        ),
      );

  group('food', () {
    test('dinner and snack slots make the dinner totals', () async {
      await food(meal: 'lunch', kcal: 700, carbs: 80, fat: 20, sodium: 900);
      await food(meal: 'dinner', kcal: 600, carbs: 70, fat: 25, sodium: 1000);
      await food(meal: 'snack', kcal: 200, carbs: 30, fat: 5, sodium: 100);

      final f = (await inputs()).food!;

      expect(f.kcal, 1500);
      expect(f.dinnerKcal, 800);
      expect(f.dinnerCarbsG, 100);
      expect(f.dinnerFatG, 30);
      expect(f.sodiumMg, 2000);
    });

    test('a day with no food logged has no food summary', () async {
      expect((await inputs()).food, isNull);
    });

    test('the alcohol estimate reads the entry name', () async {
      await food(meal: 'dinner', kcal: 150, name: 'Lager');

      expect((await inputs()).food!.alcoholG, greaterThan(10));
    });

    test(
      'caffeine without an eating time in the dinner slot is late',
      () async {
        await food(meal: 'dinner', kcal: 50, caffeine: 80);
        await food(meal: 'lunch', kcal: 50, caffeine: 95);

        expect((await inputs()).food!.lateCaffeineMg, 80);
      },
    );

    test(
      'coffee at 16:00 before a 23:00 bed is late, at 13:00 it is not',
      () async {
        await food(
          meal: 'snack',
          kcal: 5,
          caffeine: 95,
          eatenAt: DateTime(2026, 12, 8, 16),
        );
        await food(
          meal: 'breakfast',
          kcal: 5,
          caffeine: 200,
          eatenAt: DateTime(2026, 12, 8, 13),
        );

        expect((await inputs()).food!.lateCaffeineMg, 95);
      },
    );

    test('a timed coffee is judged by its time, not its slot', () async {
      await food(
        meal: 'dinner',
        kcal: 5,
        caffeine: 95,
        eatenAt: DateTime(2026, 12, 8, 10),
      );

      expect((await inputs()).food!.lateCaffeineMg, 0);
    });

    test('with no bedtime only untimed evening caffeine can be late', () async {
      await food(
        meal: 'snack',
        kcal: 5,
        caffeine: 95,
        eatenAt: DateTime(2026, 12, 8, 21),
      );
      await food(meal: 'dinner', kcal: 5, caffeine: 40);

      final d = (await repo.forNights(
        [night],
        bedtimes: {night: null},
      ))[night]!;

      expect(d.food!.lateCaffeineMg, 40);
      expect(d.food!.lastMealAt, isNull);
    });

    test('the latest eating time before bed is the last meal', () async {
      await food(
        meal: 'dinner',
        kcal: 500,
        eatenAt: DateTime(2026, 12, 8, 19, 30),
      );
      await food(
        meal: 'snack',
        kcal: 100,
        eatenAt: DateTime(2026, 12, 8, 21, 45),
      );

      expect((await inputs()).food!.lastMealAt, DateTime(2026, 12, 8, 21, 45));
    });

    test('a snack at 00:30 filed on the next diary day counts for the night '
        'before', () async {
      await food(meal: 'dinner', kcal: 500, eatenAt: DateTime(2026, 12, 8, 19));
      await food(
        dateIso: night,
        meal: 'snack',
        kcal: 300,
        eatenAt: DateTime(2026, 12, 9, 0, 30),
      );

      final f = (await inputs(bedtime: DateTime(2026, 12, 9, 1))).food!;

      expect(f.lastMealAt, DateTime(2026, 12, 9, 0, 30));
      expect(f.dinnerKcal, 800);
    });

    test('food eaten after the bedtime is not part of that night', () async {
      await food(
        dateIso: night,
        meal: 'breakfast',
        kcal: 400,
        eatenAt: DateTime(2026, 12, 9, 8),
      );
      await food(meal: 'dinner', kcal: 500, eatenAt: DateTime(2026, 12, 8, 19));

      final f = (await inputs()).food!;

      expect(f.kcal, 500);
      expect(f.lastMealAt, DateTime(2026, 12, 8, 19));
    });

    test('food logged at 23:00 without an eating time never sets the last '
        'meal', () async {
      await food(meal: 'dinner', kcal: 500);

      expect((await inputs()).food!.lastMealAt, isNull);
    });
  });

  group('training', () {
    Future<void> session({
      required DateTime start,
      required DateTime end,
      String pattern = 'squat',
      int sets = 6,
      int? rpeX10,
      int? sessionRpe,
      bool closed = true,
      DateTime? lastSetAt,
    }) async {
      final exerciseId = await db
          .into(db.exerciseCatalog)
          .insert(
            ExerciseCatalogCompanion.insert(
              slug: Value('ex-${start.microsecondsSinceEpoch}'),
              name: 'Exercise ${start.microsecondsSinceEpoch}',
              primaryMuscle: 'Quads',
              equipment: 'Barbell',
              mechanics: 'compound',
              force: 'push',
              plane: 'sagittal',
              movementPattern: Value(pattern),
            ),
          );
      final sessionId = await db
          .into(db.workoutSessions)
          .insert(
            WorkoutSessionsCompanion.insert(
              startedAt: start,
              endedAt: Value(closed ? end : null),
              sessionRpe: Value(sessionRpe),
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
      for (var i = 0; i < sets; i++) {
        await db
            .into(db.setEntries)
            .insert(
              SetEntriesCompanion.insert(
                workoutExerciseId: weId,
                setIndex: i,
                weightKg: 100,
                reps: 5,
                rpeX10: Value(rpeX10),
                isCompleted: const Value(true),
                completedAt: Value(lastSetAt),
              ),
            );
      }
    }

    test('a squat session ending at 21:30 before a 23:00 bed is late and a '
        'heavy leg day', () async {
      await session(
        start: DateTime(2026, 12, 8, 20),
        end: DateTime(2026, 12, 8, 21, 30),
      );

      final d = await inputs();
      final exposures = exposuresFor(d, const PersonalNorms());

      expect(d.sessions, hasLength(1));
      expect(d.sessions.single.tonnageKg, 3000);
      expect(d.sessions.single.lowerBodyCompoundSets, 6);
      expect(
        exposures,
        containsAll([
          DayExposure.trainingDay,
          DayExposure.lateSession,
          DayExposure.heavyLowerBody,
        ]),
      );
    });

    test('a morning session is not late, and a day without one is a rest '
        'day', () async {
      await session(
        start: DateTime(2026, 12, 8, 7),
        end: DateTime(2026, 12, 8, 8),
        pattern: 'push',
        sets: 3,
      );

      final exposures = exposuresFor(await inputs(), const PersonalNorms());

      expect(exposures, contains(DayExposure.trainingDay));
      expect(exposures, isNot(contains(DayExposure.lateSession)));
      expect(exposures, isNot(contains(DayExposure.heavyLowerBody)));
    });

    test('sets at RPE 8 or above are hard sets', () async {
      await session(
        start: DateTime(2026, 12, 8, 7),
        end: DateTime(2026, 12, 8, 8),
        pattern: 'push',
        sets: 4,
        rpeX10: 85,
        sessionRpe: 7,
      );

      final s = (await inputs()).sessions.single;

      expect(s.hardSets, 4);
      expect(s.sessionRpe, 7);
      expect(s.lowerBodyCompoundSets, 0);
    });

    test('a session never closed ends at its last completed set', () async {
      await session(
        start: DateTime(2026, 12, 8, 20),
        end: DateTime(2026, 12, 8, 20),
        closed: false,
        lastSetAt: DateTime(2026, 12, 8, 21, 50),
      );

      expect(
        (await inputs()).sessions.single.end,
        DateTime(2026, 12, 8, 21, 50),
      );
    });

    test(
      'a session never closed and with no set times ends where it began',
      () async {
        await session(
          start: DateTime(2026, 12, 8, 20),
          end: DateTime(2026, 12, 8, 20),
          closed: false,
        );

        expect((await inputs()).sessions.single.end, DateTime(2026, 12, 8, 20));
      },
    );

    test('another day\'s session is not counted', () async {
      await session(
        start: DateTime(2026, 12, 7, 20),
        end: DateTime(2026, 12, 7, 21),
      );

      expect((await inputs()).sessions, isEmpty);
    });

    test('a session that ran past midnight before bed counts for the night '
        'before', () async {
      await session(
        start: DateTime(2026, 12, 9, 0, 10),
        end: DateTime(2026, 12, 9, 1, 0),
      );

      final d = await inputs(bedtime: DateTime(2026, 12, 9, 2));

      expect(d.sessions, hasLength(1));
    });
  });

  group('the rest of the day', () {
    test('a fast running past bedtime is an overnight fast', () async {
      await fasting.insertCompletedSession(
        startedAt: DateTime(2026, 12, 8, 19),
        endedAt: DateTime(2026, 12, 9, 11),
        targetSeconds: 16 * 3600,
      );

      expect((await inputs()).fastingOvernight, isTrue);
    });

    test('a fast that ended before bed is not', () async {
      await fasting.insertCompletedSession(
        startedAt: DateTime(2026, 12, 8, 6),
        endedAt: DateTime(2026, 12, 8, 20),
        targetSeconds: 14 * 3600,
      );

      expect((await inputs()).fastingOvernight, isFalse);
    });

    test('a fast still running is judged by its target end', () async {
      await fasting.startSession(
        16 * 3600,
        customStartTime: DateTime(2026, 12, 8, 19),
      );

      expect((await inputs()).fastingOvernight, isTrue);
    });

    test('the day\'s steps come from the health samples', () async {
      await db
          .into(db.healthSamples)
          .insert(
            HealthSamplesCompanion.insert(
              dateIso: day,
              kind: 'steps',
              value: 14250,
            ),
          );

      expect((await inputs()).steps, 14250);
    });

    test('no steps sample means unknown steps', () async {
      expect((await inputs()).steps, isNull);
    });

    test('a luteal day reaches the exposures', () async {
      await cycle.logManualOverride(
        date: DateTime(2026, 12, 8),
        phase: 'luteal',
        intensity: 2,
      );

      final d = await inputs();

      expect(d.cyclePhase, 'luteal');
      expect(
        exposuresFor(d, const PersonalNorms()),
        contains(DayExposure.lutealPhase),
      );
    });

    test('the night\'s tags reach the exposures', () async {
      await tags.setTags(night, {SleepTag.stress, SleepTag.travel});

      final d = await inputs();

      expect(d.tags, {SleepTag.stress, SleepTag.travel});
      expect(
        exposuresFor(d, const PersonalNorms()),
        containsAll([DayExposure.stress, DayExposure.travel]),
      );
    });

    test('many nights are built in one call, each from its own day', () async {
      await food(meal: 'dinner', kcal: 500);
      await food(dateIso: '2026-12-09', meal: 'dinner', kcal: 900);

      final all = await repo.forNights(
        ['2026-12-09', '2026-12-10'],
        bedtimes: {
          '2026-12-09': DateTime(2026, 12, 8, 23),
          '2026-12-10': DateTime(2026, 12, 9, 23),
        },
      );

      expect(all['2026-12-09']!.food!.kcal, 500);
      expect(all['2026-12-10']!.food!.kcal, 900);
    });

    test('no nights, no inputs', () async {
      expect(await repo.forNights(const [], bedtimes: const {}), isEmpty);
    });
  });
}
