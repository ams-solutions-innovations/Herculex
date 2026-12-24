// The daily brief read from a real database: an empty account, and one with
// a night, a weigh-in, a meal and a workout behind it.

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/analytics/application/daily_brief_providers.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_models.dart';
import 'package:herculex/features/analytics/domain/daily_brief/daily_brief_composer.dart';
import 'package:herculex/features/health/application/health_providers.dart';
import 'package:herculex/features/nutrition/application/nutrition_providers.dart';
import 'package:herculex/features/nutrition/domain/meal.dart' show dateIso;
import 'package:herculex/features/programs/domain/schedule_status.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/sleep/domain/sleep_check_in.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
import '../../support/test_database.dart';

final _now = DateTime(2026, 12, 14, 8); // Monday

DateTime _day(int offset) => _now.dateOnly.addDays(offset);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late ProviderContainer container;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    db = await openTestDatabase();
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        sharedPreferencesProvider.overrideWithValue(prefs),
        clockProvider.overrideWithValue(FakeClock(_now)),
        externalWorkoutsProvider.overrideWith((ref) async => []),
        daysOfStepHistoryProvider.overrideWith((ref) async => 0),
        bedtimeReminderSetProvider.overrideWith((ref) async => false),
      ],
    );
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  Future<DailyBrief> brief() async {
    final kept = container.listen(dailyBriefProvider, (_, _) {});
    addTearDown(kept.close);
    return container.read(dailyBriefProvider.future);
  }

  Future<int> exercise(String name, String muscle) => db
      .into(db.exerciseCatalog)
      .insert(
        ExerciseCatalogCompanion.insert(
          name: name,
          primaryMuscle: muscle,
          equipment: 'Barbell',
          mechanics: 'compound',
          force: 'push',
          plane: 'horizontal',
        ),
      );

  Future<void> planned(int day, String name, List<String> muscles) async {
    final template = await db
        .into(db.workoutTemplates)
        .insert(WorkoutTemplatesCompanion.insert(name: name));
    for (var i = 0; i < muscles.length; i++) {
      await db
          .into(db.templateExercises)
          .insert(
            TemplateExercisesCompanion.insert(
              templateId: template,
              exerciseId: await exercise('$name $i', muscles[i]),
              orderIndex: i,
            ),
          );
    }
    await db
        .into(db.scheduledWorkouts)
        .insert(
          ScheduledWorkoutsCompanion.insert(
            dateIso: dateIso(_day(day)),
            templateIdOverride: Value(template),
            status: const Value(ScheduleStatus.planned),
          ),
        );
  }

  Future<void> trained(int day, int exerciseId, double kg) async {
    final at = _day(day).add(const Duration(hours: 18));
    final session = await db
        .into(db.workoutSessions)
        .insert(
          WorkoutSessionsCompanion.insert(startedAt: at, endedAt: Value(at)),
        );
    final slot = await db
        .into(db.workoutExercises)
        .insert(
          WorkoutExercisesCompanion.insert(
            sessionId: session,
            exerciseId: exerciseId,
            orderIndex: 0,
          ),
        );
    for (var i = 0; i < 4; i++) {
      await db
          .into(db.setEntries)
          .insert(
            SetEntriesCompanion.insert(
              workoutExerciseId: slot,
              setIndex: i,
              weightKg: kg,
              reps: 8,
              rpeX10: const Value(90),
              isCompleted: const Value(true),
              completedAt: Value(at),
            ),
          );
    }
  }

  test('an empty account reads as new, with nothing made up', () async {
    final result = await brief();

    expect(result.isNew, isTrue);
    expect(result.calls, isEmpty);
    expect(result.expectations, isNull);
  });

  test('Insights follows an edited morning without reopening', () async {
    final night = dateIso(_now);
    await container
        .read(sleepRepositoryProvider)
        .saveManualSleep(dateIso: night, totalHours: 7);
    final repo = container.read(sleepCheckInRepositoryProvider);
    await repo.saveMood(night, SleepMood.poor, _now);
    final sub = container.listen(dailyBriefInputsProvider, (_, _) {});
    addTearDown(sub.close);
    expect(
      (await container.read(dailyBriefInputsProvider.future)).sleep?.mood,
      SleepMood.poor,
    );
    await repo.saveMood(night, SleepMood.great, _now);
    await container.pump();
    expect(
      (await container.read(dailyBriefInputsProvider.future)).sleep?.mood,
      SleepMood.great,
    );
  });

  test('a logged account gets its calls, trends and the swap', () async {
    final sleep = container.read(sleepRepositoryProvider);
    final body = container.read(measurementsRepositoryProvider);
    final food = container.read(nutritionRepositoryProvider);
    for (var i = 0; i < 28; i++) {
      await sleep.saveManualSleep(
        dateIso: dateIso(_day(-i)),
        totalHours: 6.5,
        restingHr: 55,
      );
    }
    for (var i = 0; i < 30; i += 2) {
      await body.logMeasurement(
        dateIso: dateIso(_day(-i)),
        metric: 'bodyweight',
        value: 80 + i * 0.07,
      );
    }
    await food.upsertTarget(
      label: 'Every day',
      appliesTo: 'global',
      kcal: 2400,
      proteinG: 160,
      carbsG: 250,
      fatG: 80,
      effectiveFrom: _day(-60),
    );
    for (var i = 0; i < 20; i++) {
      await food.logQuickAdd(date: _day(-i), kcal: 500, proteinG: 40);
    }
    final squat = await exercise('Back Squat', 'Quads');
    for (var week = 3; week >= 0; week--) {
      await trained(-1 - week * 7, squat, 100.0 - week * 2.5);
    }
    // A leg day takes more than the quads with it.
    for (final muscle in ['Hamstrings', 'Glutes']) {
      await trained(-1, await exercise('$muscle lift', muscle), 80);
    }
    await planned(0, 'Legs', ['Quads', 'Hamstrings']);
    await planned(2, 'Upper', ['Chest', 'Back']);

    final result = await brief();

    expect(result.calls.map((c) => c.domain), [
      CallDomain.sleep,
      CallDomain.food,
      CallDomain.workout,
    ]);
    expect(result.calls.last.action, isA<SwapToUpper>());
    expect(result.trends.map((t) => t.source.kind), [
      TrendKind.weight,
      TrendKind.lift,
      TrendKind.sleep,
      TrendKind.protein,
      TrendKind.restingHr,
    ]);
    expect(result.story, hasLength(4));
  });

  test('Sage sums up the week, counting working sets by day', () async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('app_design', 'sage');
    final squat = await exercise('Back Squat', 'Quads');
    await trained(-1, squat, 100);
    await trained(-9, squat, 95);

    final inputs = container.listen(dailyBriefInputsProvider, (_, _) {});
    addTearDown(inputs.close);
    final read = await container.read(dailyBriefInputsProvider.future);

    expect(read.weekStory, isTrue);
    expect(read.setsByDay.map((d) => d.date), [_day(-1), _day(-9)]);
    expect(read.setsByDay.first.value, greaterThan(0));
  });

  test('Standard keeps the story it had', () async {
    final inputs = container.listen(dailyBriefInputsProvider, (_, _) {});
    addTearDown(inputs.close);

    expect(
      (await container.read(dailyBriefInputsProvider.future)).weekStory,
      isFalse,
    );
  });
}
