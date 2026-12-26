import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/workouts/domain/template_superset.dart';

void main() {
  List<TemplateRow> rows(List<int?> groups) => [
    for (var i = 0; i < groups.length; i++) (id: i + 1, group: groups[i]),
  ];

  group('linkWithNext', () {
    test('two loose exercises get a new group', () {
      expect(linkWithNext(rows([null, null]), 1), {1: 1, 2: 1});
    });

    test('a new group does not reuse an existing group id', () {
      expect(linkWithNext(rows([4, 4, null, null]), 3), {3: 5, 4: 5});
    });

    test('the next exercise joins the current group', () {
      expect(linkWithNext(rows([2, 2, null]), 2), {3: 2});
    });

    test('nothing to link below the last exercise', () {
      expect(linkWithNext(rows([null, null]), 2), isEmpty);
    });

    test('a loose exercise joins the superset below it', () {
      expect(linkWithNext(rows([null, 2, 2]), 1), {1: 2});
      // A partner left alone after the other one was removed.
      expect(linkWithNext(rows([null, 3]), 1), {1: 3});
    });

    test('two supersets become one', () {
      expect(linkWithNext(rows([1, 1, 2, 2]), 2), {3: 1, 4: 1});
    });

    test('two exercises of the same superset need nothing', () {
      expect(linkWithNext(rows([1, 1]), 1), isEmpty);
    });

    test('a circuit of ten links up', () {
      expect(linkWithNext(rows([3, 3, 3, 3, 3, 3, 3, null, null]), 7), {8: 3});
    });

    test('a group stops at the cap', () {
      final full = [for (var i = 0; i < maxSupersetMembers; i++) 1];
      expect(linkWithNext(rows([...full, null]), maxSupersetMembers), isEmpty);
      expect(
        linkWithNext(rows([...full.skip(1), null]), maxSupersetMembers - 1),
        {maxSupersetMembers: 1},
      );
    });

    test('an unknown id does nothing', () {
      expect(linkWithNext(rows([null, null]), 99), isEmpty);
    });
  });

  group('splitAfter', () {
    test('cutting a pair leaves two loose exercises', () {
      expect(splitAfter(rows([1, 1]), 1), {1: null, 2: null});
    });

    test('cutting a triple after the first frees it, keeps the pair', () {
      expect(splitAfter(rows([1, 1, 1]), 1), {1: null, 2: 2, 3: 2});
    });

    test(
      'cutting a triple after the second keeps the pair, frees the last',
      () {
        expect(splitAfter(rows([1, 1, 1]), 2), {3: null});
      },
    );

    test('cutting a group of four makes two pairs', () {
      expect(splitAfter(rows([1, 1, 1, 1]), 2), {3: 2, 4: 2});
    });

    test(
      'an exercise outside a superset, or the last member, does nothing',
      () {
        expect(splitAfter(rows([null, null]), 1), isEmpty);
        expect(splitAfter(rows([1, 1]), 2), isEmpty);
      },
    );
  });
}
