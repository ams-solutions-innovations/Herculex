import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/workout_import/domain/imported_workout.dart';
import 'package:herculex/features/workout_import/domain/replace_review.dart';

ImportedWorkout _workout(String title, DateTime start, {int minutes = 60}) =>
    ImportedWorkout(
      title: title,
      startedAt: start,
      endedAt: start.add(Duration(minutes: minutes)),
      exercises: const [],
    );

HealthSummary _summary(int id, DateTime start, {int minutes = 60}) =>
    HealthSummary(
      sessionId: id,
      title: 'Strength training',
      startedAt: start,
      endedAt: start.add(Duration(minutes: minutes)),
      caloriesKcal: 320,
    );

void main() {
  final push = _workout('Push', DateTime(2026, 11, 2, 18));
  final legs = _workout('Legs', DateTime(2026, 11, 4, 18));
  final pull = _workout('Pull', DateTime(2026, 11, 6, 18));

  group('pairReplacements', () {
    test('pairs each summary with the workout covering it', () {
      final pairs = pairReplacements(
        [
          _summary(2, DateTime(2026, 11, 4, 18, 5)),
          _summary(1, DateTime(2026, 11, 2, 18)),
        ],
        [push, legs],
      );

      expect(
        pairs.map((p) => (p.summary.sessionId, p.replacement.title)),
        [(1, 'Push'), (2, 'Legs')],
        reason: 'oldest first, the order of the workouts in the file',
      );
    });

    test('takes the workout that covers most of it when two touch', () {
      final early = _workout('Early', DateTime(2026, 11, 2, 17, 30));
      final pairs = pairReplacements(
        [_summary(1, DateTime(2026, 11, 2, 18))],
        [early, push],
      );

      expect(pairs.single.replacement.title, 'Push');
    });

    test('leaves out a summary that nothing covers', () {
      final pairs = pairReplacements(
        [_summary(1, DateTime(2026, 11, 20, 9))],
        [push],
      );

      expect(pairs, isEmpty);
    });

    test('a briefly overlapped summary is not a pair', () {
      // 5 of its 60 minutes: under the 50 % the importer demands.
      final pairs = pairReplacements(
        [_summary(1, push.endedAt.subtract(const Duration(minutes: 5)))],
        [push],
      );

      expect(pairs, isEmpty);
    });
  });

  group('resolveReplacements', () {
    final pairs = [
      ReplacePair(summary: _summary(1, push.startedAt), replacement: push),
      ReplacePair(summary: _summary(2, legs.startedAt), replacement: legs),
    ];
    final fresh = [push, legs, pull];

    test('replace deletes the summary and imports the workout', () {
      final result = resolveReplacements(
        fresh: fresh,
        pairs: pairs,
        choices: {1: ReplaceChoice.replace, 2: ReplaceChoice.replace},
      );

      expect(result.sessionsToDelete, {1, 2});
      expect(result.toImport, [push, legs, pull]);
      expect(result.skippedWorkouts, 0);
    });

    test('keep both imports the workout and keeps the summary', () {
      final result = resolveReplacements(
        fresh: fresh,
        pairs: pairs,
        choices: {1: ReplaceChoice.keepBoth, 2: ReplaceChoice.replace},
      );

      expect(result.sessionsToDelete, {2});
      expect(result.toImport, [push, legs, pull]);
    });

    test('skip leaves the summary and does not import the workout', () {
      final result = resolveReplacements(
        fresh: fresh,
        pairs: pairs,
        choices: {1: ReplaceChoice.skip, 2: ReplaceChoice.replace},
      );

      expect(result.sessionsToDelete, {2});
      expect(result.toImport, [legs, pull]);
      expect(result.skippedWorkouts, 1);
    });

    test('a workout with no summary is always imported', () {
      final result = resolveReplacements(
        fresh: fresh,
        pairs: pairs,
        choices: {1: ReplaceChoice.skip, 2: ReplaceChoice.skip},
      );

      expect(result.toImport, [pull]);
      expect(result.sessionsToDelete, isEmpty);
      expect(result.skippedWorkouts, 2);
    });

    test('an undecided pair is replaced, as imports always did', () {
      final result = resolveReplacements(
        fresh: fresh,
        pairs: pairs,
        choices: const {},
      );

      expect(result.sessionsToDelete, {1, 2});
      expect(result.toImport, fresh);
    });

    test('one workout over two summaries is skipped only if both skip', () {
      final both = [
        ReplacePair(summary: _summary(1, push.startedAt), replacement: push),
        ReplacePair(
          summary: _summary(3, push.startedAt.add(const Duration(minutes: 10))),
          replacement: push,
        ),
      ];

      final oneSkipped = resolveReplacements(
        fresh: [push],
        pairs: both,
        choices: {1: ReplaceChoice.skip, 3: ReplaceChoice.replace},
      );
      expect(oneSkipped.toImport, [push]);
      expect(oneSkipped.sessionsToDelete, {3});

      final bothSkipped = resolveReplacements(
        fresh: [push],
        pairs: both,
        choices: {1: ReplaceChoice.skip, 3: ReplaceChoice.skip},
      );
      expect(bothSkipped.toImport, isEmpty);
      expect(bothSkipped.skippedWorkouts, 1);
    });

    test('a choice for a summary that is no longer a pair is ignored', () {
      final result = resolveReplacements(
        fresh: fresh,
        pairs: pairs,
        choices: {99: ReplaceChoice.replace},
      );

      expect(result.sessionsToDelete, {1, 2});
    });
  });
}
