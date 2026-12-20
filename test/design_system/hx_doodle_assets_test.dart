import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/components/hx_doodle/hx_doodle_colors.dart';
import 'package:herculex/design_system/components/hx_doodle/hx_doodle_id.dart';

void main() {
  test('ids and files match one to one', () {
    final files = Directory(
      'assets/doodles',
    ).listSync().whereType<File>().map((f) => f.path.split('/').last).toSet();
    expect(
      HxDoodleId.values.map((i) => i.asset.split('/').last).toSet(),
      files,
    );
    expect(HxDoodleId.values.length, lessThanOrEqualTo(20)); // D5
  });

  test('every svg follows the kit rules', () {
    for (final id in HxDoodleId.values) {
      final s = File(id.asset).readAsStringSync();
      expect(s, contains('viewBox="0 0 120 120"'), reason: id.name);
      for (final banned in [
        '<text',
        'style=',
        'class=',
        'Gradient',
        'opacity=',
      ]) {
        expect(s.contains(banned), isFalse, reason: '${id.name} has $banned');
      }
      expect(s.length, lessThan(8192), reason: id.name);
    }
  });

  test('every colour is a known key', () {
    final hex = RegExp(r'#([0-9A-Fa-f]{6})\b');
    for (final id in HxDoodleId.values) {
      for (final m in hex.allMatches(File(id.asset).readAsStringSync())) {
        expect(
          HxDoodleColors.dayKeys,
          contains(int.parse(m[1]!, radix: 16)),
          reason: '${id.name} ${m[0]}',
        );
      }
    }
  });

  test('line widths stay in the kit', () {
    final w = RegExp(r'stroke-width="([^"]+)"');
    for (final id in HxDoodleId.values) {
      for (final m in w.allMatches(File(id.asset).readAsStringSync())) {
        expect(['1.8', '2', '2.2'], contains(m[1]), reason: id.name);
      }
    }
  });
}
