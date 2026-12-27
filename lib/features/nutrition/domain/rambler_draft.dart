import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/nutrition/data/gemini_food_analyzer_service.dart';
import 'package:herculex/features/nutrition/domain/food_portion.dart';

/// One food the Rambler read, waiting to be logged: the AI's estimate, the
/// database food it matched if any, and the meal it goes to.
class RamblerDraft {
  RamblerDraft(this.item, {required this.mealKey, FoodData? match})
    : match = match != null && _canWeigh(match, item) ? match : null {
    useMatch = this.match != null;
  }

  final RamblerFoodItem item;
  String mealKey;
  final FoodData? match;

  /// Whether the database food's numbers are used instead of the estimate.
  late bool useMatch;

  /// A per-serving record with no known weight cannot take an amount in grams.
  static bool _canWeigh(FoodData food, RamblerFoodItem item) =>
      !FoodPortion.isLegacy(food) ||
      FoodPortion.isNativeUnit(food, item.portionUnit) ||
      (food.servingGrams ?? 0) > 0;

  static const _weighed = {'g', 'ml'};

  /// The amount to log. A measure the food knows ("scoop") or a weight is kept
  /// as said; any other count becomes the estimated weight.
  (double, String) get portion {
    final food = useMatch ? match : null;
    final unit = item.portionUnit.trim().toLowerCase();
    if (food == null ||
        _weighed.contains(unit) ||
        FoodPortion.isNativeUnit(food, unit)) {
      return (item.portionAmount, item.portionUnit);
    }
    return (item.servingGrams, FoodPortion.isVolumeBased(food) ? 'ml' : 'g');
  }

  String get portionText {
    final (amount, unit) = portion;
    return '${FoodPortion.formatAmount(amount)} $unit'.trim();
  }

  double _of(double Function(FoodData) stored, double estimated) {
    final food = useMatch ? match : null;
    if (food == null) return estimated;
    final (amount, unit) = portion;
    return stored(food) * FoodPortion.nutritionFactor(food, amount, unit);
  }

  double get kcal => _of((f) => f.kcalPer100g, item.totalKcal);
  double get protein => _of((f) => f.proteinPer100g, item.totalProtein);
  double get carbs => _of((f) => f.carbsPer100g, item.totalCarbs);
  double get fat => _of((f) => f.fatPer100g, item.totalFat);
}
