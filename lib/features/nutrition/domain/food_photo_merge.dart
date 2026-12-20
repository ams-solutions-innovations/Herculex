/// Merging a new AI reading of a meal into a form the user may already have
/// corrected by hand.
///
/// Pure Dart: no Flutter. The AI only suggests; whatever the user typed is
/// theirs and survives any number of re-analyses.
library;

/// The most photos one analysis takes: the label, the nutrition table and the
/// plate.
const maxFoodPhotos = 3;

bool canAddFoodPhoto(int photosNow) => photosNow < maxFoodPhotos;

/// The fields of the meal form an analysis fills in.
enum FoodField {
  name,
  portionAmount,
  portionUnit,
  servingGrams,
  kcalPer100g,
  proteinPer100g,
  carbsPer100g,
  fatPer100g,
  fiberPer100g,
}

/// The form after an analysis: [analysis] for every field, except those in
/// [confirmed] (the ones the user typed in), which keep their value in
/// [current] even when it is empty. A field [analysis] did not return keeps
/// its [current] value.
Map<FoodField, String> mergeFoodAnalysis({
  required Map<FoodField, String> current,
  required Set<FoodField> confirmed,
  required Map<FoodField, String> analysis,
}) {
  final merged = Map<FoodField, String>.of(current);
  for (final entry in analysis.entries) {
    final keepsUsersValue =
        confirmed.contains(entry.key) && current.containsKey(entry.key);
    if (!keepsUsersValue) merged[entry.key] = entry.value;
  }
  return Map.unmodifiable(merged);
}
