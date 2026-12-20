import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/workout_report/domain/effort_rating.dart';
import 'package:herculex/features/workouts/data/workouts_repository.dart';

import '../../support/fake_clock.dart';
import '../../support/test_database.dart';

void main() {
  group('effort scale', () {
    test('labels follow the 1-3, 4-6, 7-8, 9-10 bands', () {
      expect(
        [for (var i = 1; i <= 10; i++) effortLabel(i)],
        [
          'Easy',
          'Easy',
          'Easy',
          'Moderate',
          'Moderate',
          'Moderate',
          'Hard',
          'Hard',
          'All out',
          'All out',
        ],
      );
    });

    test('values outside the scale are pulled in, null stays unrated', () {
      expect(normalizeEffort(0), 1);
      expect(normalizeEffort(11), 10);
      expect(normalizeEffort(7), 7);
      expect(normalizeEffort(null), isNull);
    });
  });

  group('WorkoutsRepository effort', () {
    late AppDatabase db;
    late WorkoutsRepository repo;
    late int sessionId;

    setUp(() async {
      db = await openTestDatabase();
      repo = WorkoutsRepository(db, FakeClock(DateTime(2026, 12, 20, 18)));
      sessionId = await repo.startSession();
    });

    tearDown(() => db.close());

    Future<int?> stored() async => (await (db.select(
      db.workoutSessions,
    )..where((t) => t.id.equals(sessionId))).getSingle()).sessionRpe;

    test('setSessionEffort saves, changes and clears the rating', () async {
      await repo.setSessionEffort(sessionId, 7);
      expect(await stored(), 7);
      await repo.setSessionEffort(sessionId, 9);
      expect(await stored(), 9);
      await repo.setSessionEffort(sessionId, null);
      expect(await stored(), isNull);
    });

    test('setSessionEffort clamps to 1-10', () async {
      await repo.setSessionEffort(sessionId, 42);
      expect(await stored(), 10);
    });

    test('ending the session again keeps the rating', () async {
      await repo.endSession(sessionId, endedAt: DateTime(2026, 12, 20, 19));
      await repo.setSessionEffort(sessionId, 8);

      // The duration editor on the history page ends the session again.
      await repo.endSession(sessionId, endedAt: DateTime(2026, 12, 20, 19, 30));

      expect(await stored(), 8);
    });

    test('ending with a rating stores it', () async {
      await repo.endSession(
        sessionId,
        endedAt: DateTime(2026, 12, 20, 19),
        sessionRpe: 6,
      );
      expect(await stored(), 6);
    });
  });
}
