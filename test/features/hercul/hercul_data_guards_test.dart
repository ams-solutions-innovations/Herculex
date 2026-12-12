import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/hercul/domain/hercul_context.dart';
import 'package:herculex/features/hercul/domain/hercul_data_guards.dart';

/// A number built from too little data is worse than no number: it made
/// weekly-set rules fire on a Monday and "you are under on protein" fire off a
/// single logged breakfast.
void main() {
  // 2026-12-07 is a Monday.
  final monday = DateTime(2026, 12, 7, 9);
  final thursday = DateTime(2026, 12, 10, 9);

  HerculContext full(DateTime now) => HerculContext(
    now: now,
    scalars: const {
      HerculSignals.weeklyTonnageKg: 4200,
      HerculSignals.pushPct: 70,
      HerculSignals.pullPct: 30,
      HerculSignals.sessionsThisWeek: 1,
      HerculSignals.sessionsPerWeek4w: 3,
      HerculSignals.tonnageDeltaPct7d: -40,
      HerculSignals.proteinPct7d: 0.6,
      HerculSignals.kcalPct7d: 0.7,
      HerculSignals.kcalPct14d: 0.7,
      HerculSignals.daysLogged7d: 2,
      HerculSignals.sleepAvg7dHours: 5.5,
    },
    series: const {
      HerculSignals.weeklySets: {'Chest': 2},
      HerculSignals.weightDeltaKg: {'1': 0, '7': -0.4, '30': -1.2},
    },
  );

  HerculDataDepth depth({
    int nutritionDays7d = 7,
    int nutritionDays14d = 14,
    int sleepNights7d = 7,
    List<String> weighInDates = const [
      '2026-11-01',
      '2026-12-05',
      '2026-12-06',
      '2026-12-09',
      '2026-12-10',
    ],
    DateTime? firstSessionAt,
  }) => HerculDataDepth(
    nutritionDays7d: nutritionDays7d,
    nutritionDays14d: nutritionDays14d,
    sleepNights7d: sleepNights7d,
    weighInDates: weighInDates,
    firstSessionAt: firstSessionAt ?? DateTime(2026, 9, 1),
  );

  test('a week that has only just started has no weekly signals', () {
    final guarded = HerculDataGuards.apply(full(monday), depth());

    expect(guarded.series[HerculSignals.weeklySets], isNull);
    for (final signal in [
      HerculSignals.weeklyTonnageKg,
      HerculSignals.pushPct,
      HerculSignals.pullPct,
      HerculSignals.sessionsThisWeek,
    ]) {
      expect(guarded.number(signal), isNull, reason: signal);
      expect(guarded.withheld[signal], contains('Thursday'), reason: signal);
    }
    expect(guarded.withheld[HerculSignals.weeklySets], isNotNull);
  });

  test('from Thursday the week counts', () {
    final guarded = HerculDataGuards.apply(full(thursday), depth());

    expect(guarded.number(HerculSignals.weeklySets, 'Chest'), 2);
    expect(guarded.number(HerculSignals.pushPct), 70);
  });

  test('food averages need four logged days of seven, and say how many', () {
    final guarded = HerculDataGuards.apply(
      full(thursday),
      depth(nutritionDays7d: 3, nutritionDays14d: 6),
    );

    expect(guarded.number(HerculSignals.proteinPct7d), isNull);
    expect(guarded.number(HerculSignals.kcalPct7d), isNull);
    expect(guarded.number(HerculSignals.kcalPct14d), isNull);
    expect(guarded.withheld[HerculSignals.proteinPct7d], contains('3 of 4'));
    // The count itself is the honest signal and is always available.
    expect(guarded.number(HerculSignals.daysLogged7d), 2);
  });

  test('the sleep average needs four nights', () {
    final thin = HerculDataGuards.apply(
      full(thursday),
      depth(sleepNights7d: 3),
    );
    final enough = HerculDataGuards.apply(
      full(thursday),
      depth(sleepNights7d: 4),
    );

    expect(thin.number(HerculSignals.sleepAvg7dHours), isNull);
    expect(enough.number(HerculSignals.sleepAvg7dHours), 5.5);
  });

  test('a weight change needs a weigh-in inside the window it describes', () {
    // Nothing since November: every short window would read as "0.0 kg".
    final guarded = HerculDataGuards.apply(
      full(thursday),
      depth(weighInDates: const ['2026-10-01', '2026-11-01']),
    );

    expect(guarded.series[HerculSignals.weightDeltaKg], isNull);
    expect(guarded.withheld['${HerculSignals.weightDeltaKg}:1'], isNotNull);
    expect(guarded.withheld['${HerculSignals.weightDeltaKg}:30'], isNotNull);
  });

  test('a weekly or longer weight change needs three weigh-ins', () {
    final guarded = HerculDataGuards.apply(
      full(thursday),
      depth(weighInDates: const ['2026-11-01', '2026-12-09', '2026-12-10']),
    );

    expect(guarded.number(HerculSignals.weightDeltaKg, '1'), 0);
    expect(guarded.number(HerculSignals.weightDeltaKg, '7'), isNull);
    expect(guarded.number(HerculSignals.weightDeltaKg, '30'), isNull);
  });

  test('training trends need two weeks of history', () {
    final guarded = HerculDataGuards.apply(
      full(thursday),
      depth(firstSessionAt: DateTime(2026, 12, 1)),
    );

    expect(guarded.number(HerculSignals.sessionsPerWeek4w), isNull);
    expect(guarded.number(HerculSignals.tonnageDeltaPct7d), isNull);
  });

  test('the input context is left as it was', () {
    final input = full(monday);

    HerculDataGuards.apply(input, depth(nutritionDays7d: 0));

    expect(input.number(HerculSignals.proteinPct7d), 0.6);
    expect(input.series[HerculSignals.weeklySets], isNotNull);
    expect(input.withheld, isEmpty);
  });
}
