import 'package:drift/drift.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/analytics/domain/cns_trends.dart';
import 'package:herculex/features/analytics/domain/insights_week_summary.dart';
import 'package:herculex/features/analytics/domain/training_snapshot.dart';

import '../../support/test_database.dart';

/// The Insights headline compares "this week" with last week. Where a week
/// starts is Settings → Workouts → First day of the week.
void main() {
  late AppDatabase db;
  late TrainingSnapshot snapshot;

  const cns = CnsTrendsResult(
    daily: [],
    currentLoad: 0,
    deloadSuggested: false,
    acuteWeeklyLoad: 0,
    chronicWeeklyLoad: 0,
  );

  Future<void> train(int exerciseId, DateTime day, {required double kg}) async {
    final session = await db
        .into(db.workoutSessions)
        .insert(
          WorkoutSessionsCompanion.insert(
            startedAt: day.add(const Duration(hours: 18)),
            endedAt: Value(day.add(const Duration(hours: 19))),
          ),
        );
    final we = await db
        .into(db.workoutExercises)
        .insert(
          WorkoutExercisesCompanion.insert(
            sessionId: session,
            exerciseId: exerciseId,
            orderIndex: 0,
          ),
        );
    await db
        .into(db.setEntries)
        .insert(
          SetEntriesCompanion.insert(
            workoutExerciseId: we,
            setIndex: 0,
            weightKg: kg,
            reps: 10,
            isCompleted: const Value(true),
          ),
        );
  }

  setUp(() async {
    db = await openTestDatabase();
    final bench = await db
        .into(db.exerciseCatalog)
        .insert(
          ExerciseCatalogCompanion.insert(
            name: 'Bench Press',
            primaryMuscle: 'Chest',
            equipment: 'Barbell',
            mechanics: 'compound',
            force: 'push',
            plane: 'sagittal',
          ),
        );
    // 10 reps each, so tonnage is kg x 10.
    await train(bench, DateTime(2026, 12, 6), kg: 100); // Sunday
    await train(bench, DateTime(2026, 12, 13), kg: 50); // Sunday
    await train(bench, DateTime(2026, 12, 15), kg: 20); // Tuesday
    snapshot = await TrainingSnapshot.load(db);
  });

  tearDown(() => db.close());

  // Wednesday 16 December 2026.
  final now = DateTime(2026, 12, 16, 10);

  InsightsWeekSummary summary({int? firstWeekday}) =>
      InsightsWeekSummary.compute(
        snapshot: snapshot,
        cns: cns,
        recovery: const [],
        now: now,
        firstWeekday: firstWeekday ?? DateTime.monday,
      );

  test('Monday weeks: this week is Tue 15 alone, last week is Sun 13', () {
    final s = summary();

    expect(s.sessions, 1);
    expect(s.tonnageKg, 200);
    expect(s.lastWeekTonnageKg, 500);
  });

  test('Sunday weeks: this week starts on Sun 13, last week on Sun 6', () {
    final s = summary(firstWeekday: DateTime.sunday);

    expect(s.sessions, 2);
    expect(s.tonnageKg, 700);
    expect(s.lastWeekTonnageKg, 1000);
  });
}
