import 'dart:convert';

/// Names that mean an alcoholic drink. A few are short enough to sit inside
/// other words (ginger, tale), so they are matched as whole words.
const _alcoholKeywords = [
  'beer',
  'wine',
  'vodka',
  'whiskey',
  'whisky',
  'bourbon',
  'gin',
  'rum',
  'tequila',
  'cocktail',
  'margarita',
  'mojito',
  'cider',
  'prosecco',
  'champagne',
  'ipa',
  'lager',
  'stout',
  'ale',
  'liquor',
  'liqueur',
  'brandy',
  'cognac',
  'schnapps',
  'sake',
  'soju',
  'alcohol',
];

const _wholeWordKeywords = {'ale', 'gin', 'rum', 'ipa'};

/// Grams of alcohol in a food entry.
///
/// 1. An explicit `alcohol`, `ethanol` or `alcohol_g` amount in the entry's
///    nutrient snapshot wins.
/// 2. Otherwise an alcoholic name takes the calories the macros do not
///    explain (7 kcal per gram); when the macros already explain them, 60 %
///    of the calories; with no calories at all, one standard drink (14 g).
/// 3. Anything else is zero.
///
/// A snapshot that cannot be read is skipped and reported through
/// [onSkippedSignal], and the name is used instead.
double estimateAlcoholGrams({
  required String? microsJson,
  required String? name,
  required double kcal,
  required double proteinG,
  required double carbsG,
  required double fatG,
  void Function(Object error, StackTrace stack)? onSkippedSignal,
}) {
  try {
    if (microsJson != null && microsJson.isNotEmpty) {
      final decoded = jsonDecode(microsJson);
      if (decoded is Map) {
        for (final k in const ['alcohol', 'ethanol', 'alcohol_g']) {
          final v = decoded[k];
          if (v is num && v > 0) return v.toDouble();
        }
      }
    }
  } catch (e, st) {
    onSkippedSignal?.call(e, st);
  }

  final lower = (name ?? '').toLowerCase();
  final matches = _alcoholKeywords.any((kw) {
    if (_wholeWordKeywords.contains(kw)) {
      return RegExp('\\b$kw\\b').hasMatch(lower);
    }
    return lower.contains(kw);
  });
  if (!matches) return 0;

  final unattributedKcal = kcal - (proteinG * 4.0 + carbsG * 4.0 + fatG * 9.0);
  if (unattributedKcal > 25) return unattributedKcal / 7.0;
  // The macros absorbed the calories.
  return kcal > 0 ? (kcal * 0.6) / 7.0 : 14.0;
}
