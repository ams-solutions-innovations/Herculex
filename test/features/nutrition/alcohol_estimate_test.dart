import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/nutrition/domain/alcohol_estimate.dart';

double _grams({
  String? micros,
  String? name,
  double kcal = 0,
  double protein = 0,
  double carbs = 0,
  double fat = 0,
  void Function(Object, StackTrace)? onSkipped,
}) => estimateAlcoholGrams(
  microsJson: micros,
  name: name,
  kcal: kcal,
  proteinG: protein,
  carbsG: carbs,
  fatG: fat,
  onSkippedSignal: onSkipped,
);

void main() {
  group('an explicit alcohol amount wins', () {
    test('alcohol, ethanol and alcohol_g keys are read', () {
      expect(_grams(micros: '{"alcohol": 20}', name: 'Anything'), 20);
      expect(_grams(micros: '{"ethanol": 12.5}'), 12.5);
      expect(_grams(micros: '{"alcohol_g": 9}'), 9);
    });

    test('a zero or missing amount falls through to the name', () {
      expect(_grams(micros: '{"alcohol": 0}', name: 'Green tea'), 0);
      expect(_grams(micros: '{"calcium": 100}', name: 'Green tea'), 0);
    });

    test('a broken snapshot is skipped, reported, and the name is used', () {
      Object? seen;
      final g = _grams(
        micros: '{not json',
        name: 'Lager',
        kcal: 150,
        protein: 1.6,
        carbs: 12.8,
        onSkipped: (e, _) => seen = e,
      );
      expect(seen, isNotNull);
      expect(g, closeTo((150 - (1.6 * 4 + 12.8 * 4)) / 7, 1e-9));
    });
  });

  group('by name', () {
    test('a lager takes its unaccounted calories as alcohol', () {
      // 150 kcal, 57.6 of them from macros: 92.4 kcal / 7 kcal per gram.
      expect(
        _grams(name: 'Lager', kcal: 150, protein: 1.6, carbs: 12.8),
        closeTo(13.2, 1e-9),
      );
    });

    test('the match is case-insensitive', () {
      expect(_grams(name: 'RED WINE', kcal: 125, carbs: 4), greaterThan(0));
    });

    test('ginger tea is not gin, and a tale is not an ale', () {
      expect(_grams(name: 'Ginger tea', kcal: 20), 0);
      expect(_grams(name: 'Ale', kcal: 150, carbs: 12), greaterThan(0));
      expect(_grams(name: 'Fairy tale cookie', kcal: 150), 0);
    });

    test('gin and tonic matches gin as a whole word', () {
      expect(
        _grams(name: 'Gin and tonic', kcal: 130, carbs: 8),
        greaterThan(0),
      );
    });

    test(
      'when macros already explain the calories, 60 % of them are alcohol',
      () {
        expect(
          _grams(name: 'Beer', kcal: 100, carbs: 25),
          closeTo(100 * 0.6 / 7, 1e-9),
        );
      },
    );

    test('an alcoholic name with no calories is one standard drink', () {
      expect(_grams(name: 'Whisky', kcal: 0), 14);
    });

    test('a food with no alcoholic name is zero', () {
      expect(_grams(name: 'Chicken breast', kcal: 165, protein: 31), 0);
      expect(_grams(name: null, kcal: 100), 0);
      expect(_grams(name: '', kcal: 100), 0);
    });
  });
}
