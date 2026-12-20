import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/nutrition/domain/food_photo_merge.dart';

void main() {
  const analysis = {
    FoodField.name: 'Chicken rice bowl',
    FoodField.portionAmount: '1',
    FoodField.portionUnit: 'bowl',
    FoodField.servingGrams: '420',
    FoodField.kcalPer100g: '160',
    FoodField.proteinPer100g: '12.0',
    FoodField.carbsPer100g: '18.0',
    FoodField.fatPer100g: '4.0',
    FoodField.fiberPer100g: '1.0',
  };

  group('mergeFoodAnalysis', () {
    test('the first analysis fills every field', () {
      final merged = mergeFoodAnalysis(
        current: const {},
        confirmed: const {},
        analysis: analysis,
      );

      expect(merged, analysis);
    });

    test('a field the user confirmed is never overwritten', () {
      final merged = mergeFoodAnalysis(
        current: {
          ...analysis,
          FoodField.name: 'Mum\'s pilaf',
          FoodField.servingGrams: '300',
        },
        confirmed: {FoodField.name, FoodField.servingGrams},
        analysis: {
          ...analysis,
          FoodField.name: 'Rice dish',
          FoodField.servingGrams: '510',
          FoodField.kcalPer100g: '171',
        },
      );

      expect(merged[FoodField.name], 'Mum\'s pilaf');
      expect(merged[FoodField.servingGrams], '300');
      expect(
        merged[FoodField.kcalPer100g],
        '171',
        reason: 'what the user left alone follows the better analysis',
      );
    });

    test('a confirmed field the user emptied stays empty', () {
      final merged = mergeFoodAnalysis(
        current: {...analysis, FoodField.fiberPer100g: ''},
        confirmed: {FoodField.fiberPer100g},
        analysis: analysis,
      );

      expect(merged[FoodField.fiberPer100g], '');
    });

    test('fields the analysis did not return keep what the form holds', () {
      final merged = mergeFoodAnalysis(
        current: analysis,
        confirmed: const {},
        analysis: {FoodField.kcalPer100g: '175'},
      );

      expect(merged[FoodField.name], 'Chicken rice bowl');
      expect(merged[FoodField.kcalPer100g], '175');
    });

    test('does not change the maps it was given', () {
      final current = {...analysis};
      final confirmed = {FoodField.name};
      mergeFoodAnalysis(
        current: current,
        confirmed: confirmed,
        analysis: {...analysis, FoodField.name: 'x'},
      );

      expect(current, analysis);
      expect(confirmed, {FoodField.name});
    });
  });

  group('photo limit', () {
    test('allows up to three photos', () {
      expect(maxFoodPhotos, 3);
      expect(canAddFoodPhoto(0), isTrue);
      expect(canAddFoodPhoto(2), isTrue);
      expect(canAddFoodPhoto(3), isFalse);
    });
  });
}
