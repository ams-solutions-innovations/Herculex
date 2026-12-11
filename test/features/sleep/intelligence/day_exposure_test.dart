import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/sleep/domain/intelligence/day_exposure.dart';
import 'package:herculex/features/sleep/domain/sleep_tag.dart';

final _bed = DateTime(2026, 12, 8, 23);

SessionSummary _session({
  required DateTime end,
  int? rpe,
  double tonnage = 5000,
  int hardSets = 0,
  int lowerSets = 0,
}) => SessionSummary(
  start: end.subtract(const Duration(hours: 1)),
  end: end,
  sessionRpe: rpe,
  tonnageKg: tonnage,
  hardSets: hardSets,
  lowerBodyCompoundSets: lowerSets,
);

FoodDaySummary _food({
  double kcal = 2200,
  double dinnerKcal = 600,
  double carbs = 60,
  double fat = 25,
  double sodium = 2000,
  double alcohol = 0,
  double caffeine = 0,
  DateTime? lastMealAt,
}) => FoodDaySummary(
  kcal: kcal,
  dinnerKcal: dinnerKcal,
  dinnerCarbsG: carbs,
  dinnerFatG: fat,
  sodiumMg: sodium,
  alcoholG: alcohol,
  lateCaffeineMg: caffeine,
  lastMealAt: lastMealAt,
);

DayInputs _day({
  DateTime? bedtime,
  List<SessionSummary> sessions = const [],
  FoodDaySummary? food,
  bool fasting = false,
  double? steps,
  String? cycle,
  Set<SleepTag> tags = const {},
}) => DayInputs(
  nightIso: '2026-12-08',
  bedtime: bedtime ?? _bed,
  sessions: sessions,
  food: food,
  fastingOvernight: fasting,
  steps: steps,
  cyclePhase: cycle,
  tags: tags,
);

/// 20 days of history so every personal threshold exists.
List<DayInputs> _history({int days = 20}) => [
  for (var i = 0; i < days; i++)
    DayInputs(
      nightIso: '2026-11-${(i + 1).toString().padLeft(2, '0')}',
      sessions: [
        _session(end: DateTime(2026, 11, i + 1, 18), tonnage: 4000.0 + 100 * i),
      ],
      food: _food(
        kcal: 1800.0 + 50 * i,
        dinnerKcal: 400.0 + 20 * i,
        carbs: 40.0 + 2 * i,
        fat: 15.0 + i,
        sodium: 1500.0 + 100 * i,
      ),
      steps: 6000.0 + 200 * i,
    ),
];

const _none = PersonalNorms();

void main() {
  group('personal norms', () {
    test('need 14 days with each input', () {
      final n13 = personalNorms(_history(days: 13));
      expect(n13.dinnerKcalP75, isNull);
      expect(n13.kcalP25, isNull);
      expect(n13.tonnageP75, isNull);
      expect(n13.stepsP75, isNull);
      expect(n13.sodiumP75, isNull);

      final n14 = personalNorms(_history(days: 14));
      expect(n14.dinnerKcalP75, isNotNull);
      expect(n14.kcalP25, isNotNull);
      expect(n14.tonnageP75, isNotNull);
      expect(n14.stepsP75, isNotNull);
    });

    test('use the 75th and 25th percentile', () {
      final n = personalNorms(_history());
      expect(n.dinnerKcalP75, closeTo(685, 1e-6)); // 400 + 20 * 14.25
      expect(n.kcalP25, closeTo(1800 + 50 * 4.75, 1e-6));
    });

    test('days without a value are not counted', () {
      final sparse = [
        for (var i = 0; i < 20; i++)
          DayInputs(nightIso: 'x$i', steps: i < 10 ? 5000.0 + i : null),
      ];
      expect(personalNorms(sparse).stepsP75, isNull);
    });
  });

  group('training exposures', () {
    test('a session ending 3 h before bed is late, 5 h is not', () {
      final late = exposuresFor(
        _day(sessions: [_session(end: DateTime(2026, 12, 8, 20))]),
        _none,
      );
      final early = exposuresFor(
        _day(sessions: [_session(end: DateTime(2026, 12, 8, 18))]),
        _none,
      );
      expect(late, contains(DayExposure.lateSession));
      expect(early, isNot(contains(DayExposure.lateSession)));
      expect(early, contains(DayExposure.trainingDay));
    });

    test('exactly 4 h before bed is not late', () {
      final e = exposuresFor(
        _day(sessions: [_session(end: DateTime(2026, 12, 8, 19))]),
        _none,
      );
      expect(e, isNot(contains(DayExposure.lateSession)));
    });

    test('without a bedtime nothing is late', () {
      final e = exposuresFor(
        DayInputs(
          nightIso: '2026-12-08',
          sessions: [_session(end: DateTime(2026, 12, 8, 22))],
        ),
        _none,
      );
      expect(e, isNot(contains(DayExposure.lateSession)));
      expect(e, contains(DayExposure.trainingDay));
    });

    test('a hard session is RPE 8 or six hard sets', () {
      final end = DateTime(2026, 12, 8, 17);
      expect(
        exposuresFor(_day(sessions: [_session(end: end, rpe: 8)]), _none),
        contains(DayExposure.hardSession),
      );
      expect(
        exposuresFor(_day(sessions: [_session(end: end, rpe: 7)]), _none),
        isNot(contains(DayExposure.hardSession)),
      );
      expect(
        exposuresFor(_day(sessions: [_session(end: end, hardSets: 6)]), _none),
        contains(DayExposure.hardSession),
      );
      expect(
        exposuresFor(_day(sessions: [_session(end: end, hardSets: 5)]), _none),
        isNot(contains(DayExposure.hardSession)),
      );
    });

    test('heavy lower body is six squat, hinge or lunge sets', () {
      final end = DateTime(2026, 12, 8, 17);
      expect(
        exposuresFor(_day(sessions: [_session(end: end, lowerSets: 6)]), _none),
        contains(DayExposure.heavyLowerBody),
      );
      expect(
        exposuresFor(_day(sessions: [_session(end: end, lowerSets: 5)]), _none),
        isNot(contains(DayExposure.heavyLowerBody)),
      );
    });

    test('high volume needs a personal P75 and a day at or above it', () {
      final norms = personalNorms(_history());
      final p75 = norms.tonnageP75!;
      final end = DateTime(2026, 12, 8, 17);
      expect(
        exposuresFor(
          _day(
            sessions: [_session(end: end, tonnage: p75 + 1)],
          ),
          norms,
        ),
        contains(DayExposure.highVolume),
      );
      expect(
        exposuresFor(
          _day(
            sessions: [_session(end: end, tonnage: p75 - 1)],
          ),
          norms,
        ),
        isNot(contains(DayExposure.highVolume)),
      );
      expect(
        exposuresFor(
          _day(sessions: [_session(end: end, tonnage: 99999)]),
          _none,
        ),
        isNot(contains(DayExposure.highVolume)),
      );
    });

    test('no session is a rest day', () {
      final e = exposuresFor(_day(), _none);
      expect(e, contains(DayExposure.restDay));
      expect(e, isNot(contains(DayExposure.trainingDay)));
    });

    test('the late workout tag counts as late and hard', () {
      final e = exposuresFor(_day(tags: {SleepTag.lateWorkout}), _none);
      expect(
        e,
        containsAll([DayExposure.lateSession, DayExposure.hardSession]),
      );
      expect(e, isNot(contains(DayExposure.restDay)));
    });
  });

  group('food exposures', () {
    test('alcohol is 14 g or more, or the tag', () {
      expect(
        exposuresFor(_day(food: _food(alcohol: 14)), _none),
        contains(DayExposure.alcohol),
      );
      expect(
        exposuresFor(_day(food: _food(alcohol: 13.9)), _none),
        isNot(contains(DayExposure.alcohol)),
      );
      expect(
        exposuresFor(_day(tags: {SleepTag.alcohol}), _none),
        contains(DayExposure.alcohol),
      );
    });

    test('late caffeine is 50 mg or more, or the tag', () {
      expect(
        exposuresFor(_day(food: _food(caffeine: 50)), _none),
        contains(DayExposure.lateCaffeine),
      );
      expect(
        exposuresFor(_day(food: _food(caffeine: 49)), _none),
        isNot(contains(DayExposure.lateCaffeine)),
      );
      expect(
        exposuresFor(_day(tags: {SleepTag.lateCaffeine}), _none),
        contains(DayExposure.lateCaffeine),
      );
    });

    test('a timed meal 2 h before bed is a late meal, 4 h is not', () {
      expect(
        exposuresFor(
          _day(food: _food(lastMealAt: DateTime(2026, 12, 8, 21))),
          _none,
        ),
        contains(DayExposure.lateMeal),
      );
      expect(
        exposuresFor(
          _day(food: _food(lastMealAt: DateTime(2026, 12, 8, 19))),
          _none,
        ),
        isNot(contains(DayExposure.lateMeal)),
      );
      expect(
        exposuresFor(_day(tags: {SleepTag.lateMeal}), _none),
        contains(DayExposure.lateMeal),
      );
    });

    test('untimed food is never a late meal', () {
      // 1 800 kcal logged at 23:00 without an eating time: lastMealAt is null.
      final e = exposuresFor(_day(food: _food(kcal: 1800)), _none);
      expect(e, isNot(contains(DayExposure.lateMeal)));
    });

    test('threshold exposures stay off until 14 days of history', () {
      final e = exposuresFor(
        _day(food: _food(dinnerKcal: 1500, carbs: 200, fat: 90, sodium: 6000)),
        _none,
      );
      expect(e, isNot(contains(DayExposure.heavyDinner)));
      expect(e, isNot(contains(DayExposure.highCarbDinner)));
      expect(e, isNot(contains(DayExposure.highFatDinner)));
      expect(e, isNot(contains(DayExposure.highSodium)));
    });

    test('a big dinner must clear both the personal P75 and 700 kcal', () {
      final norms = personalNorms(_history()); // P75 = 685
      expect(
        exposuresFor(_day(food: _food(dinnerKcal: 690)), norms),
        isNot(contains(DayExposure.heavyDinner)),
      );
      expect(
        exposuresFor(_day(food: _food(dinnerKcal: 710)), norms),
        contains(DayExposure.heavyDinner),
      );
      // A personal P75 above 700 raises the bar.
      const highNorms = PersonalNorms(dinnerKcalP75: 900);
      expect(
        exposuresFor(_day(food: _food(dinnerKcal: 800)), highNorms),
        isNot(contains(DayExposure.heavyDinner)),
      );
    });

    test('carb, fat and sodium need their own absolute minimum too', () {
      const norms = PersonalNorms(
        dinnerCarbsP75: 50,
        dinnerFatP75: 20,
        sodiumP75: 2500,
      );
      final big = exposuresFor(
        _day(food: _food(carbs: 85, fat: 40, sodium: 3100)),
        norms,
      );
      expect(
        big,
        containsAll([
          DayExposure.highCarbDinner,
          DayExposure.highFatDinner,
          DayExposure.highSodium,
        ]),
      );
      final modest = exposuresFor(
        _day(food: _food(carbs: 70, fat: 30, sodium: 2800)),
        norms,
      );
      expect(modest, isNot(contains(DayExposure.highCarbDinner)));
      expect(modest, isNot(contains(DayExposure.highFatDinner)));
      expect(modest, isNot(contains(DayExposure.highSodium)));
    });

    test('a low-calorie day is above zero and at or under P25', () {
      final norms = personalNorms(_history());
      final p25 = norms.kcalP25!;
      expect(
        exposuresFor(_day(food: _food(kcal: p25 - 10)), norms),
        contains(DayExposure.lowCalorieDay),
      );
      expect(
        exposuresFor(_day(food: _food(kcal: p25 + 10)), norms),
        isNot(contains(DayExposure.lowCalorieDay)),
      );
      expect(
        exposuresFor(_day(food: _food(kcal: 0)), norms),
        isNot(contains(DayExposure.lowCalorieDay)),
      );
    });

    test('an overnight fast is an exposure', () {
      expect(
        exposuresFor(_day(fasting: true), _none),
        contains(DayExposure.fastingOvernight),
      );
      expect(
        exposuresFor(_day(), _none),
        isNot(contains(DayExposure.fastingOvernight)),
      );
    });
  });

  group('body and tag exposures', () {
    test('very active is steps at or above the personal P75', () {
      final norms = personalNorms(_history());
      final p75 = norms.stepsP75!;
      expect(
        exposuresFor(_day(steps: p75 + 1), norms),
        contains(DayExposure.highSteps),
      );
      expect(
        exposuresFor(_day(steps: p75 - 1), norms),
        isNot(contains(DayExposure.highSteps)),
      );
      expect(
        exposuresFor(_day(steps: 30000), _none),
        isNot(contains(DayExposure.highSteps)),
      );
    });

    test('luteal phase', () {
      expect(
        exposuresFor(_day(cycle: 'luteal'), _none),
        contains(DayExposure.lutealPhase),
      );
      expect(
        exposuresFor(_day(cycle: 'follicular'), _none),
        isNot(contains(DayExposure.lutealPhase)),
      );
    });

    test('tags reach the exposures', () {
      final e = exposuresFor(
        _day(tags: {SleepTag.stress, SleepTag.travel, SleepTag.unwell}),
        _none,
      );
      expect(
        e,
        containsAll([
          DayExposure.stress,
          DayExposure.travel,
          DayExposure.unwell,
        ]),
      );
    });

    test('every exposure has a label, a group and a phrase', () {
      for (final e in DayExposure.values) {
        expect(e.label, isNotEmpty);
        expect(e.phrase, isNotEmpty);
        expect(ExposureGroup.values, contains(e.group));
      }
    });
  });
}
