import 'package:herculex/data/local/database.dart';

/// Words that say what kind of thing a food is, not which one: "Ultra White
/// energijska pijača" and "Monster Energy Ultra White" are one can. "Rambler"
/// and "AI" are the brand the app gives foods it logged from speech or a photo.
const _fillerWords = {
  'energy', 'energijska', 'energijski', 'drink', 'pijaca', 'napitek', //
  'rambler', 'ai', 'the', 'and', 'in', 'z', 's',
};

/// How far two entries' values per 100 g may lie apart and still be one food:
/// labels are rounded and estimates differ by a little.
const _macroToleranceG = 1.0;
const _kcalTolerance = 3.0;
const _kcalToleranceShare = 0.05;

Set<String> _distinctWords(FoodData food) =>
    distinctFoodWords('${food.name} ${food.brand ?? ''}');

/// The words that tell one food from others, without case, accents and filler.
Set<String> distinctFoodWords(String words) {
  final text = words
      .toLowerCase()
      .replaceAll(RegExp('[čć]'), 'c')
      .replaceAll('š', 's')
      .replaceAll('ž', 'z')
      .replaceAll('đ', 'd');
  return {
    for (final match in RegExp(
      r'[\p{L}\p{N}]+',
      unicode: true,
    ).allMatches(text))
      if (!_fillerWords.contains(match[0])) match[0]!,
  };
}

bool _sameValues(FoodData a, FoodData b) {
  final kcalLimit = a.kcalPer100g * _kcalToleranceShare;
  return (a.kcalPer100g - b.kcalPer100g).abs() <=
          (kcalLimit > _kcalTolerance ? kcalLimit : _kcalTolerance) &&
      (a.proteinPer100g - b.proteinPer100g).abs() <= _macroToleranceG &&
      (a.carbsPer100g - b.carbsPer100g).abs() <= _macroToleranceG &&
      (a.fatPer100g - b.fatPer100g).abs() <= _macroToleranceG;
}

/// Whether two rows are one food saved twice: the same distinct words in any
/// order, and the same values per 100 g. "Ultra White" and "Ultra Strawberry"
/// stay two drinks, and so do two foods that share only their numbers.
bool isSameFood(FoodData a, FoodData b) {
  if (a.id == b.id) return true;
  if (!_sameValues(a, b)) return false;
  final words = _distinctWords(a);
  final others = _distinctWords(b);
  return words.isNotEmpty &&
      words.length == others.length &&
      words.containsAll(others);
}

/// [foods] in order, each food once: a later copy of an earlier one is left
/// out, and so is a copy of anything in [except]. For short lists that offer
/// foods to log again; search still lists every row.
List<FoodData> withoutSameFoods(
  Iterable<FoodData> foods, {
  Iterable<FoodData> except = const [],
}) {
  final kept = <FoodData>[];
  for (final food in foods) {
    if (except.any((other) => isSameFood(other, food))) continue;
    if (kept.any((other) => isSameFood(other, food))) continue;
    kept.add(food);
  }
  return kept;
}
