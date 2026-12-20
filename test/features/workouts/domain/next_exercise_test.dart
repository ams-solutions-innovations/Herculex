import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/workouts/domain/next_exercise.dart';

typedef _Ex = ExerciseSlot;

void main() {
  // A1/A2 are a superset (group 1), B stands alone, C/D are a superset (2).
  const a1 = _Ex(id: 1, supersetGroup: 1);
  const a2 = _Ex(id: 2, supersetGroup: 1);
  const b = _Ex(id: 3);
  const c = _Ex(id: 4, supersetGroup: 2);
  const d = _Ex(id: 5, supersetGroup: 2);
  const all = [a1, a2, b, c, d];

  Map<int, bool> open(Iterable<int> ids) => {
    for (final e in all) e.id: ids.contains(e.id),
  };

  group('with superset auto-scroll on', () {
    test('a finished set of a superset hops to its partner', () {
      expect(
        nextExerciseIndex(
          all,
          a1,
          open([1, 2, 3, 4, 5]),
          supersetAutoScroll: true,
        ),
        1,
      );
    });

    test('the last exercise of a superset wraps back to the first', () {
      expect(
        nextExerciseIndex(
          all,
          a2,
          open([1, 2, 3, 4, 5]),
          supersetAutoScroll: true,
        ),
        0,
      );
    });

    test('a standalone exercise stays until it is done', () {
      expect(
        nextExerciseIndex(all, b, open([3, 4, 5]), supersetAutoScroll: true),
        2,
      );
    });

    test('when the partner is done the superset carries on alone', () {
      expect(
        nextExerciseIndex(all, a1, open([1, 3]), supersetAutoScroll: true),
        0,
      );
    });
  });

  group('with superset auto-scroll off', () {
    test('a superset exercise stays put while it has open sets', () {
      expect(
        nextExerciseIndex(
          all,
          a1,
          open([1, 2, 3, 4, 5]),
          supersetAutoScroll: false,
        ),
        0,
      );
    });

    test('once it has no open sets it moves on to the next open exercise', () {
      // A1 is done, A2 still has sets: it goes there, as it would after any
      // exercise that is finished.
      expect(
        nextExerciseIndex(all, a1, open([2, 3]), supersetAutoScroll: false),
        1,
      );
    });

    test('a finished last exercise wraps to an earlier open one', () {
      expect(
        nextExerciseIndex(all, d, open([3]), supersetAutoScroll: false),
        2,
      );
    });
  });

  test('nothing open anywhere means the workout is done', () {
    expect(
      nextExerciseIndex(all, b, open(const []), supersetAutoScroll: true),
      isNull,
    );
    expect(
      nextExerciseIndex(all, b, open(const []), supersetAutoScroll: false),
      isNull,
    );
  });

  group('exerciseFinishedHere', () {
    test('a superset moving to its partner is not a finished exercise', () {
      expect(
        exerciseFinishedHere(
          all,
          a1,
          nextIndex: 1,
          currentHasOpenSets: false,
          supersetAutoScroll: true,
        ),
        isFalse,
      );
    });

    test('with auto-scroll off, finishing a superset exercise is shown', () {
      expect(
        exerciseFinishedHere(
          all,
          a1,
          nextIndex: 1,
          currentHasOpenSets: false,
          supersetAutoScroll: false,
        ),
        isTrue,
      );
    });

    test('leaving a superset for another exercise is a finished exercise', () {
      expect(
        exerciseFinishedHere(
          all,
          a2,
          nextIndex: 2,
          currentHasOpenSets: false,
          supersetAutoScroll: true,
        ),
        isTrue,
      );
    });

    test('an exercise with open sets is not finished', () {
      expect(
        exerciseFinishedHere(
          all,
          b,
          nextIndex: 2,
          currentHasOpenSets: true,
          supersetAutoScroll: true,
        ),
        isFalse,
      );
    });
  });
}
