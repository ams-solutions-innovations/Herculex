import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/nutrition/domain/alcohol_day_summary.dart';

AlcoholCandidate _beer([double kcal = 150]) => AlcoholCandidate(
  name: 'Beer',
  kcal: kcal,
  proteinG: 1.5,
  carbsG: 12,
  fatG: 0,
);

void main() {
  test('a day without drinks has no summary', () {
    final s = AlcoholDaySummary.from(const [
      AlcoholCandidate(
        name: 'Chicken',
        kcal: 300,
        proteinG: 50,
        carbsG: 0,
        fatG: 10,
      ),
    ]);
    expect(s.hasAlcohol, isFalse);
    expect(s.noteText, '');
    expect(s.coachLine, '');
    expect(s.drinks, 0);
  });

  test('two beers become "2 drinks · ~300 kcal (Beer)"', () {
    final s = AlcoholDaySummary.from([_beer(), _beer()]);
    expect(s.drinks, 2);
    expect(s.kcal, 300);
    expect(s.noteText, '2 drinks · ~300 kcal (Beer)');
  });

  test('one drink is singular and a second name is listed once each', () {
    final s = AlcoholDaySummary.from([
      _beer(),
      const AlcoholCandidate(
        name: 'Red wine',
        kcal: 0,
        proteinG: 0,
        carbsG: 0,
        fatG: 0,
        microsJson: '{"alcohol": 14}',
      ),
    ]);
    expect(s.names, ['Beer', 'Red wine']);
    final one = AlcoholDaySummary.from([_beer()]);
    expect(one.noteText, startsWith('1 drink · '));
  });

  test('the coach line is not softened: kcal, goal, water, sleep', () {
    final s = AlcoholDaySummary.from([_beer(), _beer()], goalKcal: 2000);
    final line = s.coachLine;
    expect(line, contains('300 kcal'));
    expect(line, contains('15% of your 2000 kcal goal'));
    expect(line, contains('no protein'));
    expect(line, contains('water retention'));
    expect(line, contains('REM'));
    expect(line, contains('HRV'));
  });

  test('without a goal it names no percentage', () {
    final line = AlcoholDaySummary.from([_beer()]).coachLine;
    expect(line, isNot(contains('%')));
  });
}
