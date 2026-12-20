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
      expect(linkWithNext(rows([2, 2, null]), 2), {2: 2, 3: 2});
    });

    test('nothing to link below the last exercise', () {
      expect(linkWithNext(rows([null, null]), 2), isEmpty);
    });

    test('an exercise already in another superset is left alone', () {
      expect(linkWithNext(rows([1, null, 2, 2]), 2), isEmpty);
      expect(linkWithNext(rows([1, 1, 2, 2]), 2), isEmpty);
    });

    test('a group stops at five exercises', () {
      expect(linkWithNext(rows([1, 1, 1, 1, 1, null]), 5), isEmpty);
      expect(linkWithNext(rows([1, 1, 1, 1, null]), 4), {4: 1, 5: 1});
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
