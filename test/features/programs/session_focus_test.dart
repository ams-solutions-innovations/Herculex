import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/programs/domain/session_focus.dart';

SessionFocus _of(String name, Map<String, int> sets) => classifySession(
  name: name,
  exercises: [for (final e in sets.entries) (muscle: e.key, sets: e.value)],
);

void main() {
  test('pushing and pulling with no legs is an upper day', () {
    expect(_of('Day A', {'Chest': 4, 'Lats': 4}), SessionFocus.upper);
  });

  test('a name saying upper is enough', () {
    expect(_of('Upper B', {'Chest': 6}), SessionFocus.upper);
    expect(_of('UPPER', {}), SessionFocus.upper);
  });

  test('push and pull days are not upper days', () {
    expect(
      _of('Push', {'Chest': 6, 'Front Delts': 3, 'Triceps': 3}),
      SessionFocus.push,
    );
    expect(
      _of('Pull', {'Back': 6, 'Biceps': 3, 'Rear Delts': 3}),
      SessionFocus.pull,
    );
  });

  test('mostly legs is a lower day, whatever it is called', () {
    expect(
      _of('Day 3', {'Quads': 6, 'Glutes': 3, 'Abs': 3}),
      SessionFocus.lower,
    );
    expect(_of('Day 3', {'Quads': 6, 'Back': 3}), SessionFocus.lower);
  });

  test('legs and upper together is mixed', () {
    expect(
      _of('Full body', {'Quads': 4, 'Chest': 4, 'Back': 4}),
      SessionFocus.mixed,
    );
  });

  test('with no exercises only the name can say', () {
    expect(_of('Leg day', {}), SessionFocus.lower);
    expect(_of('Lower A', {}), SessionFocus.lower);
    expect(_of('Session 4', {}), SessionFocus.unknown);
  });

  test('catalogue muscle names count as their group', () {
    expect(_of('X', {'Shoulders': 4, 'Rhomboids': 4}), SessionFocus.upper);
  });
}
