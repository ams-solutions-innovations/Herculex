import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/workouts/data/workouts_repository.dart';
import 'package:herculex/features/workouts/domain/workout_icon_generator.dart';

import 'support/test_database.dart';

void main() {
  ExerciseCatalogData makeExercise({
    required int id,
    required String name,
    required String primaryMuscle,
    String force = 'push',
    String category = 'strength',
    String? movementPattern,
  }) {
    return ExerciseCatalogData(
      id: id,
      name: name,
      primaryMuscle: primaryMuscle,
      equipment: 'barbell',
      mechanics: 'compound',
      force: force,
      plane: 'horizontal',
      defaultRestSeconds: 120,
      isCustom: false,
      category: category,
      movementPattern: movementPattern,
      modality: 'barbell',
      cnsScore: 3,
      recoveryImpact: 3,
      loggingMetric: 'weight_reps',
      supportsWeightedBodyweight: false,
      isReviewed: true,
    );
  }

  group('WorkoutIconGenerator', () {
    test('picks ⚡ for empty list without fallback and honors fallbackName', () {
      expect(WorkoutIconGenerator.fromExercises(const []), '⚡');
      expect(
        WorkoutIconGenerator.fromExercises(const [], fallbackName: 'Leg Day'),
        '🦵',
      );
    });

    test('classifies common splits from exercise lists', () {
      expect(
        WorkoutIconGenerator.fromExercises([
          makeExercise(
            id: 1,
            name: 'Barbell Curl',
            primaryMuscle: 'Biceps',
            force: 'pull',
          ),
          makeExercise(
            id: 2,
            name: 'Rope Pushdown',
            primaryMuscle: 'Triceps',
            force: 'push',
          ),
        ]),
        '🦾',
      );

      expect(
        WorkoutIconGenerator.fromExercises([
          makeExercise(
            id: 3,
            name: 'Back Squat',
            primaryMuscle: 'Quads',
            force: 'push',
          ),
          makeExercise(
            id: 4,
            name: 'Romanian Deadlift',
            primaryMuscle: 'Hamstrings',
            force: 'pull',
          ),
        ]),
        '🦵',
      );

      expect(
        WorkoutIconGenerator.fromExercises([
          makeExercise(
            id: 5,
            name: 'Bench Press',
            primaryMuscle: 'Chest',
            force: 'push',
          ),
          makeExercise(
            id: 6,
            name: 'Overhead Press',
            primaryMuscle: 'Shoulders',
            force: 'push',
          ),
          makeExercise(
            id: 7,
            name: 'Dip',
            primaryMuscle: 'Triceps',
            force: 'push',
          ),
        ]),
        '🔥',
      );

      expect(
        WorkoutIconGenerator.fromExercises([
          makeExercise(
            id: 8,
            name: 'Barbell Row',
            primaryMuscle: 'Lats',
            force: 'pull',
          ),
          makeExercise(
            id: 9,
            name: 'Face Pull',
            primaryMuscle: 'Rear Delts',
            force: 'pull',
          ),
        ]),
        '🧲',
      );

      expect(
        WorkoutIconGenerator.fromExercises([
          makeExercise(
            id: 10,
            name: 'Bench Press',
            primaryMuscle: 'Chest',
            force: 'push',
          ),
          makeExercise(
            id: 11,
            name: 'Barbell Row',
            primaryMuscle: 'Lats',
            force: 'pull',
          ),
          makeExercise(
            id: 12,
            name: 'Back Squat',
            primaryMuscle: 'Quads',
            force: 'push',
          ),
        ]),
        '🏋️',
      );
    });

    test(
      'resolves preset program and day icons while preferring stored icons',
      () {
        expect(
          WorkoutIconGenerator.resolveProgramIcon(
            presetId: 'bear_mode_conjugate',
            programName: 'Bear Mode 12-Week Conjugate',
          ),
          '🐻',
        );
        expect(
          WorkoutIconGenerator.resolveProgramIcon(
            storedIcon: '🦈',
            presetId: 'bear_mode_conjugate',
            programName: 'Bear Mode 12-Week Conjugate',
          ),
          '🦈',
        );
        expect(
          WorkoutIconGenerator.resolveProgramDayIcon(dayName: 'Arm Day'),
          '🦾',
        );
        expect(
          WorkoutIconGenerator.resolveProgramDayIcon(dayName: 'GPP 1'),
          '⏱️',
        );
        expect(
          WorkoutIconGenerator.resolveSessionIcon(
            storedIcon: '   ',
            sessionName: 'Upper Body & Abs',
          ),
          '💪',
        );
      },
    );
  });

  group('WorkoutsRepository.endSession icon & prepared program name rules', () {
    late AppDatabase db;

    setUp(() async {
      db = await openTestDatabase();
    });

    tearDown(() => db.close());

    Future<int> seedExercise(String name, String muscle, String force) {
      return db
          .into(db.exerciseCatalog)
          .insert(
            ExerciseCatalogCompanion.insert(
              name: name,
              primaryMuscle: muscle,
              equipment: 'dumbbell',
              mechanics: 'compound',
              force: force,
              plane: 'horizontal',
            ),
          );
    }

    Future<void> logExerciseSet(
      int sessionId,
      int exerciseId,
      int order,
    ) async {
      final weId = await db
          .into(db.workoutExercises)
          .insert(
            WorkoutExercisesCompanion.insert(
              sessionId: sessionId,
              exerciseId: exerciseId,
              orderIndex: order,
            ),
          );
      await db
          .into(db.setEntries)
          .insert(
            SetEntriesCompanion.insert(
              workoutExerciseId: weId,
              setIndex: 0,
              weightKg: 60,
              reps: 8,
              isCompleted: const Value(true),
            ),
          );
    }

    test('free workout gets auto-generated name and matching icon', () async {
      final curlId = await seedExercise('Barbell Curl', 'Biceps', 'pull');
      final triId = await seedExercise('Skullcrusher', 'Triceps', 'push');

      final repo = WorkoutsRepository(db, const SystemClock());
      final sessionId = await repo.startSession();
      await logExerciseSet(sessionId, curlId, 0);
      await logExerciseSet(sessionId, triId, 1);

      await repo.endSession(sessionId);

      final finished = await (db.select(
        db.workoutSessions,
      )..where((t) => t.id.equals(sessionId))).getSingle();
      expect(finished.name, 'Arm Day');
      expect(finished.icon, '🦾');
    });

    test(
      'prepared program workout preserves program day name and gets icon',
      () async {
        final chestId = await seedExercise('Incline DB Press', 'Chest', 'push');
        final absId = await seedExercise('Hanging Leg Raise', 'Abs', 'pull');

        final programId = await db
            .into(db.programs)
            .insert(
              ProgramsCompanion.insert(name: 'Bear Mode 12-Week Conjugate'),
            );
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
                name: 'Upper',
                icon: const Value('💪'),
              ),
            );

        final sessionId = await db
            .into(db.workoutSessions)
            .insert(
              WorkoutSessionsCompanion.insert(
                name: const Value('Workout'),
                startedAt: DateTime(2026, 12, 6, 10, 0),
              ),
            );
        await db
            .into(db.scheduledWorkouts)
            .insert(
              ScheduledWorkoutsCompanion.insert(
                dateIso: '2026-12-06',
                programId: Value(programId),
                programDayId: Value(dayId),
                completedSessionId: Value(sessionId),
                status: const Value('in_progress'),
              ),
            );
        await logExerciseSet(sessionId, chestId, 0);
        await logExerciseSet(sessionId, absId, 1);

        final repo = WorkoutsRepository(db, const SystemClock());
        await repo.endSession(sessionId);

        final finished = await (db.select(
          db.workoutSessions,
        )..where((t) => t.id.equals(sessionId))).getSingle();
        // Even though exercises look like "Chest & Abs", the prepared program's
        // canonical day name ("Upper") is kept rather than auto-generated.
        expect(finished.name, 'Upper');
        expect(finished.icon, '💪');
      },
    );
  });
}
