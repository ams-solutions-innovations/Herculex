import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/sleep/domain/intelligence/pattern_stats.dart';

void main() {
  group('permutationPValue', () {
    test('is small for clearly separated groups', () {
      final p = permutationPValue(
        [10, 11, 12, 13, 14, 15],
        [1, 2, 3, 4, 5, 6, 7, 8, 9, 2, 3, 4],
        permutations: 999,
        seed: 1,
      );
      expect(p, lessThan(0.01));
    });

    test('is large for identical distributions', () {
      final a = [for (var i = 0; i < 10; i++) i.toDouble()];
      final b = [for (var i = 0; i < 20; i++) (i % 10).toDouble()];
      final p = permutationPValue(a, b, permutations: 999, seed: 1);
      expect(p, greaterThan(0.5));
    });

    test('is never below 1 / (permutations + 1) and never above 1', () {
      final p = permutationPValue(
        [100, 101, 102],
        [1, 2, 3, 4],
        permutations: 99,
        seed: 3,
      );
      expect(p, greaterThanOrEqualTo(1 / 100));
      expect(p, lessThanOrEqualTo(1));
    });

    test('is the same on every run for one seed', () {
      final a = <double>[3.0, 5, 8, 9, 12];
      final b = <double>[1.0, 2, 4, 4, 6, 7, 7];
      expect(
        permutationPValue(a, b, permutations: 999, seed: 42),
        permutationPValue(a, b, permutations: 999, seed: 42),
      );
    });

    test('does not reorder its inputs', () {
      final a = <double>[9.0, 1, 5];
      final b = <double>[2.0, 8, 4, 6];
      permutationPValue(a, b, permutations: 50, seed: 1);
      expect(a, [9.0, 1, 5]);
      expect(b, [2.0, 8, 4, 6]);
    });
  });

  group('benjaminiHochberg', () {
    test('keeps the right discoveries', () {
      expect(benjaminiHochberg([0.001, 0.02, 0.04, 0.3], q: 0.1), [
        true,
        true,
        true,
        false,
      ]);
    });

    test('keeps the input order', () {
      expect(benjaminiHochberg([0.3, 0.04, 0.001, 0.02], q: 0.1), [
        false,
        true,
        true,
        true,
      ]);
    });

    test('is step-up: a later rank that passes keeps the ones before it', () {
      // 0.07 fails its own bound (0.1 * 2 / 3) but 0.08 passes at rank 3.
      expect(benjaminiHochberg([0.001, 0.07, 0.08], q: 0.1), [
        true,
        true,
        true,
      ]);
      expect(benjaminiHochberg([0.001, 0.07, 0.2], q: 0.1), [
        true,
        false,
        false,
      ]);
    });

    test('nothing passes when every p is large', () {
      expect(benjaminiHochberg([0.5, 0.6, 0.9], q: 0.1), [false, false, false]);
    });

    test('an empty list gives an empty list', () {
      expect(benjaminiHochberg(const [], q: 0.1), isEmpty);
    });
  });
}
