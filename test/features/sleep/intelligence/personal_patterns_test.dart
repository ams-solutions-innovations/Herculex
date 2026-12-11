import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/sleep/domain/intelligence/day_exposure.dart';
import 'package:herculex/features/sleep/domain/intelligence/night_features.dart';
import 'package:herculex/features/sleep/domain/intelligence/personal_patterns.dart';

import 'fixtures.dart';

const _asOf = '2026-12-08';

/// Which nights (by index) carry [exposure]; every other night is listed with
/// no exposure so it still counts as an unexposed night.
Map<String, Set<DayExposure>> _exposures(
  List<NightFeatures> nights,
  Map<DayExposure, Set<int>> byExposure,
) => {
  for (var i = 0; i < nights.length; i++)
    nights[i].dateIso: {
      for (final e in byExposure.entries)
        if (e.value.contains(i)) e.key,
    },
};

/// Every [step]th night from [first], up to [count] of them.
Set<int> _every(int step, {int first = 3, required int count}) => {
  for (var k = 0; k < count; k++) first + k * step,
};

List<PersonalPattern> _find(
  List<NightFeatures> nights,
  Map<DayExposure, Set<int>> byExposure,
) => findPersonalPatterns(
  nights: nights,
  exposuresByNight: _exposures(nights, byExposure),
  asOfIso: _asOf,
);

PersonalPattern? _pick(
  List<PersonalPattern> all,
  DayExposure e,
  PatternOutcome o,
) {
  for (final p in all) {
    if (p.exposure == e && p.outcome == o) return p;
  }
  return null;
}

void main() {
  test('alcohol nights show a higher sleeping heart rate', () {
    final base = syntheticNights(count: 90, endIso: _asOf);
    final alcohol = _every(7, count: 12);
    final nights = [
      for (var i = 0; i < base.length; i++)
        alcohol.contains(i) ? adjust(base[i], hrDelta: 6) : base[i],
    ];
    final p = _pick(
      _find(nights, {DayExposure.alcohol: alcohol}),
      DayExposure.alcohol,
      PatternOutcome.sleepingHr,
    )!;
    expect(p.delta, closeTo(6, 1.5));
    expect(p.isWorse, isTrue);
    expect(p.nWith, 12);
    expect(p.nWithout, 78);
    expect(p.strength, PatternStrength.consistent);
    expect(p.nOnEffectSide, greaterThanOrEqualTo(10));
    expect(p.effectMads, greaterThan(0.5));
    expect(p.pValue, lessThan(0.05));
  });

  test(
    'late heavy leg days show shorter deep sleep, marked as an estimate',
    () {
      final base = syntheticNights(count: 90, endIso: _asOf);
      final legs = _every(7, first: 2, count: 12);
      final nights = [
        for (var i = 0; i < base.length; i++)
          legs.contains(i) ? adjust(base[i], deepDelta: -25) : base[i],
      ];
      final p = _pick(
        _find(nights, {DayExposure.heavyLowerBody: legs}),
        DayExposure.heavyLowerBody,
        PatternOutcome.deep,
      )!;
      expect(p.delta, closeTo(-25, 6));
      expect(p.isWorse, isTrue);
      expect(p.outcome.isEstimate, isTrue);
    },
  );

  test('HRV is compared in milliseconds', () {
    final base = syntheticNights(count: 90, endIso: _asOf, hrvMs: 60);
    final drinks = _every(7, count: 12);
    final nights = [
      for (var i = 0; i < base.length; i++)
        drinks.contains(i) ? adjust(base[i], hrvFactor: 0.7) : base[i],
    ];
    final p = _pick(
      _find(nights, {DayExposure.alcohol: drinks}),
      DayExposure.alcohol,
      PatternOutcome.hrv,
    )!;
    expect(p.delta, closeTo(-18, 5));
    expect(p.medianWithout, closeTo(60, 5));
    expect(p.isWorse, isTrue);
  });

  test('bedtime is measured against the usual bedtime, later is worse', () {
    final base = syntheticNights(count: 80, endIso: _asOf);
    final lateNights = _every(6, count: 11);
    final nights = [
      for (var i = 0; i < base.length; i++)
        lateNights.contains(i) ? adjust(base[i], bedShiftMin: 60) : base[i],
    ];
    final p = _pick(
      _find(nights, {DayExposure.lateCaffeine: lateNights}),
      DayExposure.lateCaffeine,
      PatternOutcome.bedtime,
    )!;
    expect(p.delta, closeTo(60, 10));
    expect(p.isWorse, isTrue);
  });

  test('a better-direction pattern is not worse', () {
    final base = syntheticNights(count: 90, endIso: _asOf, hrvMs: 60);
    final good = _every(7, count: 12);
    final nights = [
      for (var i = 0; i < base.length; i++)
        good.contains(i) ? adjust(base[i], hrvFactor: 1.3) : base[i],
    ];
    final p = _pick(
      _find(nights, {DayExposure.restDay: good}),
      DayExposure.restDay,
      PatternOutcome.hrv,
    )!;
    expect(p.delta, greaterThan(10));
    expect(p.isWorse, isFalse);
  });

  test('few exposed nights are emerging, many are consistent', () {
    final base = syntheticNights(count: 90, endIso: _asOf);
    PersonalPattern? run(int exposed) {
      final idx = _every(9, count: exposed);
      final nights = [
        for (var i = 0; i < base.length; i++)
          idx.contains(i) ? adjust(base[i], hrDelta: 8) : base[i],
      ];
      return _pick(
        _find(nights, {DayExposure.alcohol: idx}),
        DayExposure.alcohol,
        PatternOutcome.sleepingHr,
      );
    }

    expect(run(5)!.strength, PatternStrength.emerging);
    expect(run(10)!.strength, PatternStrength.consistent);
  });

  test('pure noise yields no patterns', () {
    final nights = syntheticNights(count: 120, endIso: _asOf);
    final rng = math.Random(11);
    final flags = {
      for (final e in [
        DayExposure.alcohol,
        DayExposure.lateCaffeine,
        DayExposure.heavyDinner,
        DayExposure.hardSession,
        DayExposure.lutealPhase,
      ])
        e: {
          for (var i = 0; i < nights.length; i++)
            if (rng.nextDouble() < 0.15) i,
        },
    };
    expect(_find(nights, flags), isEmpty);
  });

  test('needs 4 exposed and 8 unexposed nights', () {
    PersonalPattern? run(int total, int exposed) {
      final base = syntheticNights(count: total, endIso: _asOf);
      final idx = {for (var k = 0; k < exposed; k++) k * 2 + 1};
      final nights = [
        for (var i = 0; i < base.length; i++)
          idx.contains(i) ? adjust(base[i], hrDelta: 12) : base[i],
      ];
      return _pick(
        _find(nights, {DayExposure.alcohol: idx}),
        DayExposure.alcohol,
        PatternOutcome.sleepingHr,
      );
    }

    expect(run(40, 3), isNull);
    expect(run(40, 4), isNotNull);
    expect(run(11, 4), isNull); // 4 exposed, 7 unexposed
    expect(run(12, 4), isNotNull); // 4 exposed, 8 unexposed
  });

  test('vitals from a second device are left out', () {
    final base = syntheticNights(count: 100, endIso: _asOf);
    final ringNights = {for (var i = 90; i < 100; i++) i};
    final nights = [
      for (var i = 0; i < base.length; i++)
        ringNights.contains(i)
            ? adjust(base[i], hrDelta: 12, hrSource: 'ring')
            : base[i],
    ];
    final all = _find(nights, {DayExposure.alcohol: ringNights});
    expect(_pick(all, DayExposure.alcohol, PatternOutcome.sleepingHr), isNull);
  });

  test('nights older than the lookback are ignored', () {
    final base = syntheticNights(count: 200, endIso: _asOf);
    final old = _every(6, first: 2, count: 12); // the oldest nights
    final nights = [
      for (var i = 0; i < base.length; i++)
        old.contains(i) ? adjust(base[i], hrDelta: 12) : base[i],
    ];
    expect(
      _pick(
        _find(nights, {DayExposure.alcohol: old}),
        DayExposure.alcohol,
        PatternOutcome.sleepingHr,
      ),
      isNull,
    );
  });

  test('nights with no exposure entry are not used', () {
    final base = syntheticNights(count: 90, endIso: _asOf);
    final idx = _every(7, count: 12);
    final nights = [
      for (var i = 0; i < base.length; i++)
        idx.contains(i) ? adjust(base[i], hrDelta: 6) : base[i],
    ];
    final map = _exposures(
      nights,
      {DayExposure.alcohol: idx},
    )..removeWhere((iso, _) => nights.indexWhere((n) => n.dateIso == iso) < 30);
    final all = findPersonalPatterns(
      nights: nights,
      exposuresByNight: map,
      asOfIso: _asOf,
    );
    final p = _pick(all, DayExposure.alcohol, PatternOutcome.sleepingHr)!;
    expect(p.nWith + p.nWithout, 60);
  });

  test('results are sorted by the size of the effect', () {
    final base = syntheticNights(count: 100, endIso: _asOf);
    final a = _every(8, first: 1, count: 12);
    final b = _every(8, first: 4, count: 12);
    final nights = [
      for (var i = 0; i < base.length; i++)
        if (a.contains(i))
          adjust(base[i], hrDelta: 4)
        else if (b.contains(i))
          adjust(base[i], hrDelta: 9)
        else
          base[i],
    ];
    final all = _find(nights, {
      DayExposure.alcohol: a,
      DayExposure.lateCaffeine: b,
    });
    expect(all.length, greaterThanOrEqualTo(2));
    for (var i = 1; i < all.length; i++) {
      expect(
        all[i - 1].effectMads.abs(),
        greaterThanOrEqualTo(all[i].effectMads.abs()),
      );
    }
  });

  test('results are identical across runs', () {
    final base = syntheticNights(count: 90, endIso: _asOf);
    final idx = _every(7, count: 12);
    final nights = [
      for (var i = 0; i < base.length; i++)
        idx.contains(i) ? adjust(base[i], hrDelta: 6) : base[i],
    ];
    final first = _find(nights, {DayExposure.alcohol: idx});
    final second = _find(nights, {DayExposure.alcohol: idx});
    expect(first.length, second.length);
    for (var i = 0; i < first.length; i++) {
      expect(first[i].exposure, second[i].exposure);
      expect(first[i].outcome, second[i].outcome);
      expect(first[i].pValue, second[i].pValue);
      expect(first[i].delta, second[i].delta);
    }
  });

  test('the outcomes carry their labels and directions', () {
    expect(PatternOutcome.totalSleep.higherIsBetter, isTrue);
    expect(PatternOutcome.awake.higherIsBetter, isFalse);
    expect(PatternOutcome.sleepingHr.higherIsBetter, isFalse);
    expect(PatternOutcome.hrv.higherIsBetter, isTrue);
    expect(PatternOutcome.bedtime.unit, 'min');
    expect(PatternOutcome.deep.isEstimate, isTrue);
    expect(PatternOutcome.rem.isEstimate, isTrue);
    expect(PatternOutcome.sleepingHr.isEstimate, isFalse);
  });
}
