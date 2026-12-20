import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/workouts/domain/history_months.dart';

typedef _W = ({DateTime start, Duration? length});

_W w(DateTime start, {int? minutes}) =>
    (start: start, length: minutes == null ? null : Duration(minutes: minutes));

List<HistoryMonth<_W>> monthsOf(List<_W> items) =>
    groupByMonth(items, startOf: (i) => i.start, lengthOf: (i) => i.length);

void main() {
  group('groupByMonth', () {
    test('keeps newest-first order and counts each month', () {
      final months = monthsOf([
        w(DateTime(2026, 12, 18, 18), minutes: 60),
        w(DateTime(2026, 12, 2, 7), minutes: 45),
        w(DateTime(2026, 11, 28, 19), minutes: 70),
        w(DateTime(2026, 10, 1, 12), minutes: 30),
      ]);

      expect(
        [for (final m in months) m.month],
        [DateTime(2026, 12), DateTime(2026, 11), DateTime(2026, 10)],
      );
      expect([for (final m in months) m.count], [2, 1, 1]);
      expect(months.first.totalTime, const Duration(minutes: 105));
    });

    test('a workout without an end adds no time but still counts', () {
      final months = monthsOf([
        w(DateTime(2026, 12, 18), minutes: 50),
        w(DateTime(2026, 12, 10)),
      ]);

      expect(months.single.count, 2);
      expect(months.single.totalTime, const Duration(minutes: 50));
    });

    test('the same month in a different year is its own group', () {
      final months = monthsOf([
        w(DateTime(2026, 1, 5), minutes: 10),
        w(DateTime(2025, 1, 5), minutes: 10),
      ]);

      expect(months, hasLength(2));
    });

    test('the last minute of a month and the first of the next split', () {
      final months = monthsOf([
        w(DateTime(2026, 12, 1, 0, 0), minutes: 30),
        w(DateTime(2026, 11, 30, 23, 59), minutes: 30),
      ]);

      expect(
        [for (final m in months) m.month],
        [DateTime(2026, 12), DateTime(2026, 11)],
      );
    });

    test('an empty history has no months', () {
      expect(monthsOf(const []), isEmpty);
    });
  });

  test('trained time reads in hours and minutes', () {
    expect(formatTrainedTime(const Duration(minutes: 45)), '45 min');
    expect(formatTrainedTime(const Duration(hours: 4)), '4 h');
    expect(
      formatTrainedTime(const Duration(hours: 4, minutes: 12)),
      '4 h 12 min',
    );
    expect(formatTrainedTime(Duration.zero), '0 min');
  });
}
