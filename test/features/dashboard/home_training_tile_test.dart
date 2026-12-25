import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/dashboard/application/home_greeting_providers.dart';
import 'package:herculex/features/dashboard/application/home_today_providers.dart';
import 'package:herculex/features/steps/application/steps_providers.dart';
import 'package:herculex/features/steps/domain/step_record.dart';

import '../../support/home_fixtures.dart';
import '../../support/test_database.dart';

/// The Sage TRAINING tile has to see a workout nobody planned, such as one
/// added from Apple Health.
void main() {
  final now = DateTime(2026, 12, 19, 18);
  late AppDatabase db;

  setUp(() async => db = await openTestDatabase());
  tearDown(() => db.close());

  Future<void> session(
    DateTime start, {
    bool finished = true,
    int? microWorkoutId,
    DateTime? deletedAt,
  }) => db
      .into(db.workoutSessions)
      .insert(
        WorkoutSessionsCompanion.insert(
          startedAt: start,
          endedAt: Value(
            finished ? start.add(const Duration(minutes: 45)) : null,
          ),
          microWorkoutId: Value(microWorkoutId),
          deletedAt: Value(deletedAt),
        ),
      );

  Future<String> training({List<Override> overrides = const []}) async {
    final c = container(
      now: now,
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        trainedOnProvider.overrideWith((ref, day) => watchTrainedOn(db, day)),
        todayStepsProvider.overrideWith(
          (ref) => Stream<StepRecord?>.value(null),
        ),
        ...overrides,
      ],
    );
    c.listen(homeTilesProvider, (_, _) {});
    await Future<void>.delayed(const Duration(milliseconds: 50));
    return c.read(homeTilesProvider)[1].value;
  }

  test('a workout nobody planned, finished today, reads Done', () async {
    await session(DateTime(2026, 12, 19, 7));
    expect(await training(), 'Done');
  });

  test('nothing today reads Rest day', () async {
    await session(DateTime(2026, 12, 18, 23, 30));
    expect(await training(), 'Rest day');
  });

  test('a running workout is not done yet', () async {
    await session(DateTime(2026, 12, 19, 17), finished: false);
    expect(await training(), 'Rest day');
  });

  test('a deleted workout does not count', () async {
    await session(DateTime(2026, 12, 19, 7), deletedAt: now);
    expect(await training(), 'Rest day');
  });

  test('a mini workout alone leaves the rest day', () async {
    // Only the link matters here, not the task it points at.
    await db.customStatement('PRAGMA foreign_keys = OFF');
    await session(DateTime(2026, 12, 19, 7), microWorkoutId: 1);
    expect(await training(), 'Rest day');
  });

  test('a planned workout still to do keeps its name', () async {
    await session(DateTime(2026, 12, 19, 7));
    expect(await training(overrides: morning()), 'Legs');
  });
}
