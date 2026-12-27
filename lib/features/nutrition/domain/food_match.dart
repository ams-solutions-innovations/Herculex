import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/nutrition/domain/same_food.dart';

/// Brands the app gives foods whose numbers an AI guessed. Matching a new
/// guess to an old one would pass it off as a database food.
const _estimateBrands = {'rambler ai', 'herculex ai'};

/// Longest a food name may be beyond what was said, in words, and still be
/// taken without the member ever having logged it.
const _spareWords = 1;

/// A word without its plural or case ending: "jajca" and "Jajce", "eggs" and
/// "egg" are one food.
String foodWordStem(String word) =>
    word.length >= 4 ? word.replaceFirst(RegExp(r'[aeious]$'), '') : word;

Set<String> _stems(String text) => {
  for (final word in distinctFoodWords(text)) foodWordStem(word),
};

/// The database food that a spoken or photographed [name] clearly means, or
/// null. Every word said must be in the food's name or brand. A food with
/// more words than were said counts only when the member has logged it, or
/// when two or more words matched and at most one is left over.
///
/// [loggedRank] maps a food id to how recently it was logged, 0 the newest.
FoodData? matchFood(
  String name,
  Iterable<FoodData> candidates, {
  Map<int, int> loggedRank = const {},
}) {
  final said = _stems(name);
  if (said.isEmpty) return null;

  FoodData? best;
  (int, int, int)? bestScore;
  for (final food in candidates) {
    if (_estimateBrands.contains(food.brand?.toLowerCase())) continue;
    final own = _stems(food.name);
    final all = _stems('${food.name} ${food.brand ?? ''}');
    if (!all.containsAll(said)) continue;

    final exact =
        (own.length == said.length && own.containsAll(said)) ||
        all.length == said.length;
    final rank = loggedRank[food.id];
    final spare = all.length - said.length;
    if (!exact && rank == null && (said.length < 2 || spare > _spareWords)) {
      continue;
    }

    // Lower is better: the exact name, then the latest logged, then the
    // shortest.
    final score = (exact ? 0 : 1, rank ?? 1 << 30, spare);
    if (bestScore == null || _isBefore(score, bestScore)) {
      best = food;
      bestScore = score;
    }
  }
  return best;
}

bool _isBefore((int, int, int) a, (int, int, int) b) {
  if (a.$1 != b.$1) return a.$1 < b.$1;
  if (a.$2 != b.$2) return a.$2 < b.$2;
  return a.$3 < b.$3;
}
