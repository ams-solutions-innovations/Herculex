import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/workouts/domain/past_workout.dart';

void main() {
  final now = DateTime(2026, 12, 19, 18, 7);

  String? problem({DateTime? startedAt, int minutes = 60, String kcal = ''}) =>
      pastWorkoutProblem(
        startedAt: startedAt ?? DateTime(2026, 12, 19, 7),
        minutes: minutes,
        kcalText: kcal,
        now: now,
      );

  test('a finished workout with no calories typed can be saved', () {
    expect(problem(), isNull);
    expect(problem(kcal: ' 420 '), isNull);
  });

  test('a workout that has not ended yet is refused', () {
    expect(
      problem(startedAt: DateTime(2026, 12, 19, 17, 30)),
      contains('end in the future'),
    );
  });

  test('a duration outside 1 minute to 24 hours is refused', () {
    final long = DateTime(2026, 12, 1);
    expect(problem(startedAt: long, minutes: 0), isNotNull);
    expect(problem(startedAt: long, minutes: 1441), isNotNull);
    expect(problem(startedAt: long, minutes: 1440), isNull);
  });

  test('calories that are not a sensible whole number are refused', () {
    for (final text in ['0', '20001', 'abc', '12.5']) {
      expect(problem(kcal: text), contains('Calories'), reason: text);
    }
    expect(parseKcal(''), isNull);
    expect(parseKcal('20000'), 20000);
  });

  test('the form opens on a workout that just ended', () {
    expect(defaultPastStart(now), DateTime(2026, 12, 19, 17, 5));
    expect(
      defaultPastStart(DateTime(2026, 12, 19, 0, 30)),
      DateTime(2026, 12, 18, 23, 30),
    );
  });
}
