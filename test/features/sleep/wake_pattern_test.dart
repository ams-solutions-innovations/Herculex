import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';
import 'package:herculex/features/sleep/domain/wake_pattern.dart';

/// The night ending on [day] December 2026; the 3rd was a Thursday.
SleepRecord _night(int day, int hour, int minute, {double hours = 7}) {
  final wake = DateTime(2026, 12, day, hour, minute);
  return SleepRecord(
    dateIso: '2026-12-${day.toString().padLeft(2, '0')}',
    totalHours: hours,
    bedtime: wake.subtract(Duration(minutes: (hours * 60).round())),
    wakeTime: wake,
  );
}

void main() {
  WeekdayWake on(List<WeekdayWake> pattern, int weekday) =>
      pattern.firstWhere((d) => d.weekday == weekday);

  test('gives the middle wake time and spread of each weekday', () {
    final pattern = wakeByWeekday([
      _night(3, 6, 30),
      _night(10, 6, 40),
      _night(17, 6, 50),
      _night(24, 7, 0),
      // One lie-in does not drag a median.
      _night(31, 11, 0),
      _night(4, 8, 0),
    ]);

    expect(pattern.map((d) => d.weekday), [1, 2, 3, 4, 5, 6, 7]);
    final thursday = on(pattern, DateTime.thursday);
    expect(thursday.nights, 5);
    expect(thursday.typical, 6 * 60 + 50);
    expect(thursday.early, 6 * 60 + 40);
    expect(thursday.late, 7 * 60);

    final friday = on(pattern, DateTime.friday);
    expect(friday.nights, 1);
    expect(friday.typical, isNull, reason: 'too few mornings to say');
  });

  test('naps and unknown wake times are left out', () {
    final pattern = wakeByWeekday([
      _night(3, 15, 0, hours: 1),
      const SleepRecord(dateIso: '2026-12-10', totalHours: 7),
    ]);

    expect(pattern.every((d) => d.nights == 0), isTrue);
  });

  test('times either side of midnight average to midnight', () {
    final pattern = wakeByWeekday([
      _night(3, 23, 50),
      _night(10, 23, 50),
      _night(17, 0, 10),
      _night(24, 0, 10),
    ]);

    expect(on(pattern, DateTime.thursday).typical, 0);
  });
}
