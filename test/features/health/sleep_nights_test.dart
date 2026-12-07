import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/health/domain/sleep_nights.dart';

void main() {
  test('a night 23:00–07:00 belongs to the day you woke', () {
    expect(
      sleepHoursByNight([
        (DateTime(2026, 12, 5, 23), DateTime(2026, 12, 6, 7)),
      ]),
      {'2026-12-06': 8.0},
    );
  });

  test('three nights become three days', () {
    final r = sleepHoursByNight([
      (DateTime(2026, 12, 3, 23), DateTime(2026, 12, 4, 6)),
      (DateTime(2026, 12, 4, 23), DateTime(2026, 12, 5, 7)),
      (DateTime(2026, 12, 5, 22), DateTime(2026, 12, 6, 6, 30)),
    ]);
    expect(r, {'2026-12-04': 7.0, '2026-12-05': 8.0, '2026-12-06': 8.5});
  });

  test('a 15:00 nap counts for that day, one ending 18:30 for the next', () {
    final r = sleepHoursByNight([
      (DateTime(2026, 12, 6, 14), DateTime(2026, 12, 6, 15)),
      (DateTime(2026, 12, 6, 17, 30), DateTime(2026, 12, 6, 18, 30)),
    ]);
    expect(r, {'2026-12-06': 1.0, '2026-12-07': 1.0});
  });

  test('overlapping phone and watch stages are counted once', () {
    final r = sleepHoursByNight([
      (DateTime(2026, 12, 5, 23), DateTime(2026, 12, 6, 7)), // phone
      (DateTime(2026, 12, 5, 23, 30), DateTime(2026, 12, 6, 3)), // watch
    ]);
    expect(r, {'2026-12-06': 8.0});
  });

  test('stages that touch end to end are one block', () {
    final r = sleepHoursByNight([
      (DateTime(2026, 12, 6, 2), DateTime(2026, 12, 6, 3)),
      (DateTime(2026, 12, 5, 23), DateTime(2026, 12, 6, 2)),
    ]);
    expect(r, {'2026-12-06': 4.0});
  });

  test('zero-length and inverted intervals are ignored', () {
    final t = DateTime(2026, 12, 6, 3);
    expect(
      sleepHoursByNight([(t, t), (t, t.subtract(const Duration(hours: 1)))]),
      isEmpty,
    );
  });
}
