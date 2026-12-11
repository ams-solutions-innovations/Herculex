import 'dart:math' as math;

import 'package:herculex/features/sleep/domain/intelligence/robust_stats.dart';

/// Two-sided permutation test on the difference of medians. The p-value is
/// `(hits + 1) / (permutations + 1)`, where a hit is a shuffle whose
/// difference is at least as large as the observed one. The shuffles come
/// from `Random(seed)`, so the same input always gives the same answer.
double permutationPValue(
  List<double> a,
  List<double> b, {
  required int permutations,
  required int seed,
}) {
  final observed = (median(a) - median(b)).abs();
  final pooled = [...a, ...b];
  final rng = math.Random(seed);
  var hits = 0;
  for (var i = 0; i < permutations; i++) {
    pooled.shuffle(rng);
    final diff =
        (median(pooled.sublist(0, a.length)) - median(pooled.sublist(a.length)))
            .abs();
    // A tolerance so equal differences are not lost to rounding.
    if (diff >= observed - 1e-9) hits++;
  }
  return (hits + 1) / (permutations + 1);
}

/// Benjamini–Hochberg: true for each p-value that is a discovery at false
/// discovery rate [q], in the order of [p].
List<bool> benjaminiHochberg(List<double> p, {required double q}) {
  final m = p.length;
  final order = List<int>.generate(m, (i) => i)
    ..sort((a, b) => p[a].compareTo(p[b]));
  var kMax = 0;
  for (var rank = 1; rank <= m; rank++) {
    if (p[order[rank - 1]] <= q * rank / m) kMax = rank;
  }
  final result = List<bool>.filled(m, false);
  for (var rank = 0; rank < kMax; rank++) {
    result[order[rank]] = true;
  }
  return result;
}
