import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/labs/domain/labs_headline.dart';
import 'package:herculex/features/labs/domain/labs_models.dart';

LabsFinding _finding(
  String id,
  LabsCategory category, {
  double? delta,
  bool logged = true,
}) => LabsFinding(
  id: id,
  category: category,
  title: id,
  detail: '',
  support: logged ? 'Change you logged' : 'Collecting data',
  points: [
    if (logged)
      LabsObservation(
        id: id,
        category: category,
        metric: 'm',
        at: DateTime(2026, 12, 1),
        value: 1,
        unit: '',
        source: 'test',
      ),
  ],
  coverage: 1,
  delta: delta,
);

List<String> _ids(List<LabsFinding> findings) => [
  for (final f in findings) f.id,
];

void main() {
  final a = LabsCategory.values[0];
  final b = LabsCategory.values[1];
  final c = LabsCategory.values[2];

  test('the best three of every category, kept together', () {
    final found = headlineFindings([
      for (var i = 1; i <= 5; i++) _finding('a$i', a, delta: 1),
      _finding('b1', b, delta: 1),
    ]);

    expect(_ids(found), ['a1', 'a2', 'a3', 'b1']);
  });

  test('a result that did not move gives its place to one that did', () {
    final found = headlineFindings([
      _finding('flat', a, delta: 0),
      _finding('up', a, delta: 0.3),
      _finding('down', a, delta: -0.3),
      _finding('also', a, delta: 2),
    ]);

    expect(_ids(found), ['up', 'down', 'also']);
  });

  test('a category with nothing logged takes no room up front', () {
    final found = headlineFindings([
      _finding('a1', a, delta: 1),
      _finding('empty', c, logged: false),
    ]);

    expect(_ids(found), ['a1']);
  });

  test('the full list only sinks what did not move', () {
    final all = [
      _finding('flat', a, delta: 0),
      _finding('empty', c, logged: false),
      _finding('up', b, delta: 1),
    ];

    expect(_ids(movedFirst(all)), ['up', 'flat', 'empty']);
  });

  test(
    'a result with nothing to compare yet comes after the measured ones',
    () {
      final found = headlineFindings([
        _finding('collecting', a),
        _finding('flat', a, delta: 0),
        _finding('collecting2', a),
        _finding('up', a, delta: 1),
      ]);

      expect(_ids(found), ['up', 'flat', 'collecting']);
    },
  );
}
