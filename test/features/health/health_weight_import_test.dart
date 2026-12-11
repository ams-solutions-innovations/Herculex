import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/health/domain/health_weight_import.dart';

HealthWeightSample _at(int day, int hour, double kg, [int minute = 0]) =>
    HealthWeightSample(at: DateTime(2026, 8, day, hour, minute), kg: kg);

/// The weights chosen, by day.
Map<String, double> _plan(
  List<HealthWeightSample> samples, {
  Set<String> taken = const {},
}) => {
  for (final e in healthWeightsToImport(
    samples: samples,
    daysWithBodyweight: taken,
  ).entries)
    e.key: e.value.kg,
};

void main() {
  test('the newest sample of a day wins', () {
    expect(_plan([_at(12, 21, 80.9), _at(12, 7, 80.2)]), {'2026-08-12': 80.9});
  });

  test('a day with a logged weight keeps it', () {
    expect(_plan([_at(12, 7, 80.2)], taken: {'2026-08-12'}), isEmpty);
  });

  test('each day is imported separately', () {
    expect(_plan([_at(10, 7, 81), _at(11, 7, 80.5), _at(12, 7, 80)]), {
      '2026-08-10': 81.0,
      '2026-08-11': 80.5,
      '2026-08-12': 80.0,
    });
  });

  test('implausible weights are ignored', () {
    expect(
      _plan([
        _at(9, 7, 0),
        _at(10, 7, 12),
        _at(11, 7, 450),
        _at(12, 7, double.nan),
      ]),
      isEmpty,
    );
  });

  test('an implausible newer sample does not hide a real one', () {
    expect(_plan([_at(12, 7, 80.2), _at(12, 9, 3)]), {'2026-08-12': 80.2});
  });

  test('a sample just after midnight belongs to the new day', () {
    expect(_plan([_at(12, 0, 80.2, 5)]), {'2026-08-12': 80.2});
  });

  test('a UTC timestamp counts on its local day', () {
    final local = DateTime(2026, 8, 12, 0, 30);
    expect(_plan([HealthWeightSample(at: local.toUtc(), kg: 80.2)]), {
      '2026-08-12': 80.2,
    });
  });

  test('a day keeps the time of the sample it takes its weight from', () {
    final chosen = healthWeightsToImport(
      samples: [_at(12, 21, 80.9), _at(12, 7, 80.2, 12)],
      daysWithBodyweight: const {},
    );

    expect(chosen['2026-08-12']?.at, DateTime(2026, 8, 12, 21));
  });
}
