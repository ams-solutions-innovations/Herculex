import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/features/dashboard/domain/streaks.dart';
import 'package:herculex/features/programs/application/programs_providers.dart';

/// Daylight-saving regressions. EU clocks went forward on 2026-03-29 and back
/// on 2026-10-25; in a zone without DST these pass trivially, and in
/// Europe/Ljubljana (where the app is developed) they failed before
/// `CalendarDateMath` replaced `Duration(days: n)` arithmetic.
void main() {
  group('addDays', () {
    test('lands on local midnight across both changes', () {
      expect(DateTime(2026, 3, 30).addDays(-1), DateTime(2026, 3, 29));
      expect(DateTime(2026, 3, 28).addDays(1), DateTime(2026, 3, 29));
      expect(DateTime(2026, 10, 26).addDays(-1), DateTime(2026, 10, 25));
      expect(DateTime(2026, 3, 30).addDays(-7), DateTime(2026, 3, 23));
    });

    test('keeps the wall-clock time and the zone', () {
      expect(
        DateTime(2026, 3, 28, 20, 15).addDays(1),
        DateTime(2026, 3, 29, 20, 15),
      );
      final utc = DateTime.utc(2026, 3, 28, 6);
      expect(utc.addDays(2), DateTime.utc(2026, 3, 30, 6));
      expect(utc.addDays(2).isUtc, isTrue);
    });

    test('rolls over months and years', () {
      expect(DateTime(2026, 12, 31).addDays(1), DateTime(2027, 1, 1));
      expect(DateTime(2026, 3, 1).addDays(-1), DateTime(2026, 2, 28));
    });
  });

  group('calendarDaysUntil', () {
    test('counts calendar days across the spring change', () {
      // 23-hour day in between: `difference().inDays` said 0.
      expect(DateTime(2026, 3, 29).calendarDaysUntil(DateTime(2026, 3, 30)), 1);
      expect(DateTime(2026, 4, 1).calendarDaysUntil(DateTime(2026, 3, 28)), -4);
    });

    test('ignores the time of day', () {
      expect(
        DateTime(2026, 5, 4, 23, 59).calendarDaysUntil(DateTime(2026, 5, 5)),
        1,
      );
    });
  });

  test('the March 2026 month grid has all 42 cells', () {
    // Mon 23 Feb – Sun 5 Apr. MonthCalendar used to count 41 and drop 5 Apr.
    final range = ScheduleRange.monthGrid(DateTime(2026, 3, 15));
    final from = DateTime.parse(range.fromIso);
    final to = DateTime.parse(range.toIso);
    expect(from.calendarDaysUntil(to) + 1, 42);
  });

  group('streaks across the spring change', () {
    test('a daily streak keeps counting through 29 March', () {
      final days = [for (var d = 25; d <= 31; d++) DateTime(2026, 3, d, 18)];
      final streak = StreakCalculator.daily(days, DateTime(2026, 3, 31, 21));
      expect(streak.current, 7);
      expect(streak.best, 7);
      expect(streak.activeToday, isTrue);
    });

    test('a weekly streak keeps counting through the change', () {
      final sessions = [
        DateTime(2026, 3, 18), // week of 16 Mar
        DateTime(2026, 3, 25), // week of 23 Mar (contains the change)
        DateTime(2026, 4, 1), // week of 30 Mar
      ];
      final streak = StreakCalculator.weekly(sessions, DateTime(2026, 4, 2));
      expect(streak.current, 3);
      expect(streak.best, 3);
    });
  });
}
