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

  String svg(HxDoodleId id) => File(id.asset).readAsStringSync();
  List<String> elements(HxDoodleId id) => [
    for (final m in RegExp(r'<[a-z][^>]*>').allMatches(svg(id))) m[0]!,
  ];

  // Night colours hang on these names.
  test('every blob is named', () {
    for (final id in HxDoodleId.values) {
      expect(
        'id="blob"'.allMatches(svg(id)),
        hasLength(id == HxDoodleId.wakeUp ? 2 : 1),
        reason: id.name,
      );
    }
  });

  test('face features and hair use the detail ink', () {
    for (final id in HxDoodleId.values) {
      for (final e in elements(id)) {
        if (e.contains('stroke-width="1.8"')) {
          expect(e, contains('stroke="#1C2B21"'), reason: '${id.name} $e');
        }
        if (e.contains('r=".9"')) {
          expect(e, contains('fill="#1C2B21"'), reason: '${id.name} $e');
        }
        if (e.contains('fill="#1C2B22"')) {
          // The battery cap sits on the blob, so it keeps the line ink.
          expect(e, contains('x="103"'), reason: '${id.name} $e');
        }
      }
    }
  });

  test('breathe arms change ink where they cross the shirt', () {
    final s = svg(HxDoodleId.breathe);
    for (final d in [
      'M51 64 L40 82 L46 84',
      'M69 64 L80 82 L74 84',
      'M46 84 L50 86',
      'M74 84 L70 86',
    ]) {
      expect(s, contains(d));
    }
  });
}
