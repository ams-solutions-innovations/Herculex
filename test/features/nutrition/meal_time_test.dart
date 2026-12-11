import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/nutrition/domain/meal_time.dart';

void main() {
  final diary = DateTime(2026, 12, 8);

  test('a time before 04:00 lands on the next calendar day', () {
    expect(
      eatenAtFor(diaryDate: diary, hour: 0, minute: 30),
      DateTime(2026, 12, 9, 0, 30),
    );
    expect(
      eatenAtFor(diaryDate: diary, hour: 3, minute: 59),
      DateTime(2026, 12, 9, 3, 59),
    );
  });

  test('04:00 and later stay on the diary day', () {
    expect(
      eatenAtFor(diaryDate: diary, hour: 4, minute: 0),
      DateTime(2026, 12, 8, 4),
    );
    expect(
      eatenAtFor(diaryDate: diary, hour: 23, minute: 45),
      DateTime(2026, 12, 8, 23, 45),
    );
  });

  test('a diary date carrying a time of day is read as its day', () {
    expect(
      eatenAtFor(diaryDate: DateTime(2026, 12, 8, 21, 10), hour: 1, minute: 0),
      DateTime(2026, 12, 9, 1),
    );
  });

  group('with the current time', () {
    test('a small-hours time already past on today\'s diary stays today', () {
      // 02:00 on 8 December, diary open on 8 December, user picks 01:15.
      expect(
        eatenAtFor(
          diaryDate: diary,
          hour: 1,
          minute: 15,
          now: DateTime(2026, 12, 8, 2),
        ),
        DateTime(2026, 12, 8, 1, 15),
      );
    });

    test('yesterday\'s diary seen after midnight still rolls forward', () {
      // 10:00 on 9 December, diary open on 8 December, user picks 00:30.
      expect(
        eatenAtFor(
          diaryDate: diary,
          hour: 0,
          minute: 30,
          now: DateTime(2026, 12, 9, 10),
        ),
        DateTime(2026, 12, 9, 0, 30),
      );
    });

    test('a diary day still to come keeps the rollover', () {
      expect(
        eatenAtFor(
          diaryDate: DateTime(2026, 12, 9),
          hour: 0,
          minute: 30,
          now: DateTime(2026, 12, 8, 23),
        ),
        DateTime(2026, 12, 10, 0, 30),
      );
    });

    test('hours from 04:00 never move, whatever the current time', () {
      expect(
        eatenAtFor(
          diaryDate: diary,
          hour: 22,
          minute: 0,
          now: DateTime(2026, 12, 8, 2),
        ),
        DateTime(2026, 12, 8, 22),
      );
    });
  });

  test('the rollover crosses a month and a daylight-saving change', () {
    expect(
      eatenAtFor(diaryDate: DateTime(2026, 12, 31), hour: 0, minute: 15),
      DateTime(2027, 1, 1, 0, 15),
    );
    // 2026-03-28 is the evening before the spring change in Europe.
    expect(
      eatenAtFor(diaryDate: DateTime(2026, 3, 28), hour: 1, minute: 0),
      DateTime(2026, 3, 29, 1),
    );
  });
}
