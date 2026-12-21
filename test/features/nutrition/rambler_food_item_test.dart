import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/nutrition/data/gemini_food_analyzer_service.dart';

RamblerFoodItem item({
  required double grams,
  required double amount,
  required String unit,
}) => RamblerFoodItem(
  name: 'x',
  servingGrams: grams,
  portionAmount: amount,
  portionUnit: unit,
  kcalPer100g: 300,
  proteinPer100g: 10,
  carbsPer100g: 50,
  fatPer100g: 7,
);

void main() {
  test('a counted portion shows its count, not its grams', () {
    expect(item(grams: 124, amount: 2, unit: 'kos').portionText, '2 kos');
    expect(item(grams: 25, amount: 2, unit: 'rezina').portionText, '2 rezina');
    expect(item(grams: 15, amount: 1, unit: 'žlica').portionText, '1 žlica');
    expect(item(grams: 125, amount: 125, unit: 'g').portionText, '125 g');
  });

  test('plus on a counted portion adds one piece and scales the grams', () {
    final i = item(grams: 124, amount: 2, unit: 'kos');
    i.stepPortion(1);
    expect(i.portionAmount, 3);
    expect(i.servingGrams, closeTo(186, 0.001));
    expect(i.portionText, '3 kos');
    expect(i.totalKcal, closeTo(558, 0.001));
  });

  test('minus on a counted portion stops at one piece', () {
    final i = item(grams: 124, amount: 2, unit: 'kos');
    i.stepPortion(-1);
    expect(i.portionAmount, 1);
    expect(i.servingGrams, closeTo(62, 0.001));
    i.stepPortion(-1);
    expect(i.portionAmount, 1);
    expect(i.servingGrams, closeTo(62, 0.001));
  });

  test('grams still move by 25 and stay at 10 or more', () {
    final i = item(grams: 125, amount: 125, unit: 'g');
    i.stepPortion(1);
    expect(i.portionAmount, 150);
    expect(i.servingGrams, 150);
    final small = item(grams: 20, amount: 20, unit: 'g');
    small.stepPortion(-1);
    expect(small.portionAmount, 10);
    expect(small.servingGrams, 10);
    small.stepPortion(-1);
    expect(small.portionAmount, 10);
  });
}
