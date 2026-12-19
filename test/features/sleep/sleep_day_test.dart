import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/sleep/domain/sleep_day.dart';

/// A sleep from [bed] to [wake].
SleepSpan _sleep(DateTime bed, DateTime wake) =>
    SleepSpan(start: bed, end: wake);

void main() {
  group('sleepDayFor around the cut-off', () {
    test('23:59 is the evening of that date', () {
      final day = sleepDayFor(DateTime(2026, 12, 18, 23, 59));
      expect(day.date, DateTime(2026, 12, 18));
      expect(day.phase, SleepDayPhase.evening);
      expect(day.isEvening, isTrue);
    });

    test('00:01 is still the previous date\'s evening', () {
      final day = sleepDayFor(DateTime(2026, 12, 19, 0, 1));
      expect(day.date, DateTime(2026, 12, 18));
      expect(day.phase, SleepDayPhase.evening);
    });

    test('00:30 is still the previous date\'s evening', () {
      final day = sleepDayFor(DateTime(2026, 12, 19, 0, 30));
      expect(day.date, DateTime(2026, 12, 18));
      expect(day.isEvening, isTrue);
    });

    test('03:59 is still the previous date\'s evening', () {
      final day = sleepDayFor(DateTime(2026, 12, 19, 3, 59));
      expect(day.date, DateTime(2026, 12, 18));
      expect(day.phase, SleepDayPhase.evening);
    });

    test('04:00 sharp is the morning of the new date', () {
      final day = sleepDayFor(DateTime(2026, 12, 19, 4));
      expect(day.date, DateTime(2026, 12, 19));
      expect(day.phase, SleepDayPhase.morning);
    });

    test('04:01 is the morning of the new date', () {
      final day = sleepDayFor(DateTime(2026, 12, 19, 4, 1));
      expect(day.date, DateTime(2026, 12, 19));
      expect(day.phase, SleepDayPhase.morning);
      expect(day.isEvening, isFalse);
    });

    test('midday is still morning, the evening starts at 15:00', () {
      expect(
        sleepDayFor(DateTime(2026, 12, 19, 14, 59)).phase,
        SleepDayPhase.morning,
      );
      final evening = sleepDayFor(DateTime(2026, 12, 19, 15));
      expect(evening.phase, SleepDayPhase.evening);
      expect(evening.date, DateTime(2026, 12, 19));
    });

    test('the cut-off can be moved', () {
      final at0530 = DateTime(2026, 12, 19, 5, 30);
      expect(sleepDayFor(at0530).phase, SleepDayPhase.morning);
      final later = sleepDayFor(at0530, cutoffHour: 6);
      expect(later.date, DateTime(2026, 12, 18));
      expect(later.phase, SleepDayPhase.evening);
    });

    test('the previous date crosses a month and a year', () {
      expect(
        sleepDayFor(DateTime(2026, 3, 1, 0, 30)).date,
        DateTime(2026, 2, 28),
      );
      expect(
        sleepDayFor(DateTime(2027, 1, 1, 0, 30)).date,
        DateTime(2026, 12, 31),
      );
    });
  });

  group('sleepDayFor once a sleep has ended', () {
    test('a session that ended at 02:00 starts the morning at 02:00', () {
      final woke = DateTime(2026, 12, 19, 2);
      final slept = _sleep(DateTime(2026, 12, 18, 21), woke);
      final day = sleepDayFor(DateTime(2026, 12, 19, 2, 5), lastSleep: slept);
      expect(day.date, DateTime(2026, 12, 19));
      expect(day.phase, SleepDayPhase.morning);
    });

    test('the same session is not over a minute before it ends', () {
      final slept = _sleep(
        DateTime(2026, 12, 18, 21),
        DateTime(2026, 12, 19, 2),
      );
      final day = sleepDayFor(DateTime(2026, 12, 19, 1, 59), lastSleep: slept);
      expect(day.date, DateTime(2026, 12, 18));
      expect(day.phase, SleepDayPhase.evening);
    });

    test('a nap in the evening does not end the evening', () {
      final nap = _sleep(
        DateTime(2026, 12, 19, 0, 10),
        DateTime(2026, 12, 19, 0, 50),
      );
      final day = sleepDayFor(DateTime(2026, 12, 19, 1), lastSleep: nap);
      expect(day.date, DateTime(2026, 12, 18));
      expect(day.phase, SleepDayPhase.evening);
    });

    test('a sleep that ended before midnight does not count at 00:30', () {
      final early = _sleep(
        DateTime(2026, 12, 18, 18),
        DateTime(2026, 12, 18, 23, 30),
      );
      final day = sleepDayFor(DateTime(2026, 12, 19, 0, 30), lastSleep: early);
      expect(day.date, DateTime(2026, 12, 18));
      expect(day.phase, SleepDayPhase.evening);
    });

    test('last night\'s sleep does not hurry the next night\'s evening', () {
      final lastNight = _sleep(
        DateTime(2026, 12, 17, 23),
        DateTime(2026, 12, 18, 7),
      );
      final day = sleepDayFor(
        DateTime(2026, 12, 19, 0, 30),
        lastSleep: lastNight,
      );
      expect(day.date, DateTime(2026, 12, 18));
      expect(day.phase, SleepDayPhase.evening);
    });

    test('after the cut-off a sleep changes nothing', () {
      final slept = _sleep(
        DateTime(2026, 12, 18, 23),
        DateTime(2026, 12, 19, 7),
      );
      final day = sleepDayFor(DateTime(2026, 12, 19, 9), lastSleep: slept);
      expect(day.date, DateTime(2026, 12, 19));
      expect(day.phase, SleepDayPhase.morning);
    });
  });

  group('sleepDayFor on the daylight-saving nights (Europe)', () {
    // Spring forward, 2026-03-29: the clock jumps 02:00 to 03:00. These are
    // wall-clock readings, so the machine's own zone does not matter.
    test('the spring night stays one evening until 04:00', () {
      for (final at in [
        DateTime(2026, 3, 29, 0, 30),
        DateTime(2026, 3, 29, 1, 59),
        DateTime(2026, 3, 29, 3, 30),
        DateTime(2026, 3, 29, 3, 59),
      ]) {
        final day = sleepDayFor(at);
        expect(day.date, DateTime(2026, 3, 28), reason: '$at');
        expect(day.phase, SleepDayPhase.evening, reason: '$at');
      }
      final morning = sleepDayFor(DateTime(2026, 3, 29, 4, 1));
      expect(morning.date, DateTime(2026, 3, 29));
      expect(morning.phase, SleepDayPhase.morning);
    });

    test('the evening date is a midnight, not 23:00 or 01:00', () {
      final day = sleepDayFor(DateTime(2026, 3, 29, 3, 30));
      expect(day.date.hour, 0);
      expect(day.date.minute, 0);
    });

    test('a spring night sleep that ended at 03:10 starts the morning', () {
      final slept = _sleep(
        DateTime(2026, 3, 28, 22),
        DateTime(2026, 3, 29, 3, 10),
      );
      final day = sleepDayFor(DateTime(2026, 3, 29, 3, 20), lastSleep: slept);
      expect(day.date, DateTime(2026, 3, 29));
      expect(day.phase, SleepDayPhase.morning);
    });

    // Fall back, 2026-10-25: 02:00 to 03:00 happens twice.
    test('the autumn night stays one evening until 04:00', () {
      for (final at in [
        DateTime(2026, 10, 25, 0, 30),
        DateTime(2026, 10, 25, 2, 30),
        DateTime(2026, 10, 25, 3, 59),
      ]) {
        final day = sleepDayFor(at);
        expect(day.date, DateTime(2026, 10, 24), reason: '$at');
        expect(day.phase, SleepDayPhase.evening, reason: '$at');
      }
      final morning = sleepDayFor(DateTime(2026, 10, 25, 4, 1));
      expect(morning.date, DateTime(2026, 10, 25));
      expect(morning.phase, SleepDayPhase.morning);
    });

    test('a sleep ended at 02:00 on the autumn night starts the morning', () {
      final slept = _sleep(
        DateTime(2026, 10, 24, 21),
        DateTime(2026, 10, 25, 2),
      );
      final day = sleepDayFor(DateTime(2026, 10, 25, 2, 30), lastSleep: slept);
      expect(day.date, DateTime(2026, 10, 25));
      expect(day.phase, SleepDayPhase.morning);
    });
  });

  group('sleepDayFor guards', () {
    test('a cut-off at or after the evening hour is refused', () {
      expect(
        () => sleepDayFor(DateTime(2026, 12, 19, 1), cutoffHour: 15),
        throwsArgumentError,
      );
    });
  });
}
