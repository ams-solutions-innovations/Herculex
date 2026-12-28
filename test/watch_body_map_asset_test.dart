// The watch cannot run Dart, so it carries the phone's body map as points.
// This keeps the copy in step. After changing the map, rewrite it with:
//   HX_WRITE=1 flutter test test/watch_body_map_asset_test.dart
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/analytics/domain/muscle_recovery_v3.dart';
import 'package:herculex/features/analytics/presentation/widgets/body_map_geometry.dart';

/// [path]'s outline as [count] points, in tenths of a figure unit.
List<List<double>> _outline(Path path, int count) {
  final metric = path.computeMetrics().first;
  double round(double value) => (value * 10).roundToDouble() / 10;
  return [
    for (var i = 0; i < count; i++)
      if (metric.getTangentForOffset(metric.length * i / count)
          case final tangent?)
        [round(tangent.position.dx), round(tangent.position.dy)],
  ];
}

Map<String, dynamic> _asset() => {
  'width': BodyMapGeometry.figureWidth,
  'height': BodyMapGeometry.figureHeight,
  'silhouette': [
    for (final part in BodyMapGeometry.silhouetteParts()) _outline(part, 48),
  ],
  for (final side in BodySide.values)
    side.name: [
      for (final (muscle, path) in BodyMapGeometry.regions(side))
        {'muscle': muscle, 'points': _outline(path, 32)},
    ],
};

void main() {
  test('the watch draws the same body map as the phone', () {
    final expected = jsonEncode(_asset());
    final file = File('ios/HerculexWatch/body_map.json');
    if (Platform.environment['HX_WRITE'] == '1') {
      file.writeAsStringSync(expected);
    }

    expect(file.existsSync(), isTrue, reason: 'body_map.json is missing');
    expect(
      file.readAsStringSync(),
      expected,
      reason: 'rewrite it with HX_WRITE=1',
    );
  });

  test('every muscle group can be coloured on the watch', () {
    final asset = _asset();
    final drawn = {
      for (final side in ['front', 'back'])
        for (final region in asset[side] as List)
          (region as Map)['muscle'] as String,
    };

    expect(drawn, containsAll(MuscleRecoveryV3.groups));
  });
}
