import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/core/utils/calendar_dates.dart';

void main() {
  // Wed 16 Dec 2026.
  final wednesday = DateTime(2026, 12, 16, 14, 30);

  group('weekStart', () {
    test('defaults to Monday', () {
      expect(wednesday.weekStart(), DateTime(2026, 12, 14));
    });

    test('a Sunday week starts on the Sunday before', () {
      expect(
        wednesday.weekStart(firstWeekday: DateTime.sunday),
        DateTime(2026, 12, 13),
      );
    });

    test('a Saturday week starts on the Saturday before', () {
      expect(
        wednesday.weekStart(firstWeekday: DateTime.saturday),
        DateTime(2026, 12, 12),
      );
    });

    test('the first weekday itself is its own week start', () {
      expect(
        DateTime(2026, 12, 13, 23, 59).weekStart(firstWeekday: DateTime.sunday),
        DateTime(2026, 12, 13),
      );
    });

    test('a day before the first weekday belongs to the previous week', () {
      // Sat 12 Dec with weeks starting on Sunday: the week began Sun 6 Dec.
      expect(
        DateTime(2026, 12, 12).weekStart(firstWeekday: DateTime.sunday),
        DateTime(2026, 12, 6),
      );
    });

    test('crosses the spring DST change on a calendar day', () {
      // Sun 29 Mar 2026 is the 23-hour day in Europe.
      expect(DateTime(2026, 3, 31).weekStart(), DateTime(2026, 3, 30));
      expect(
        DateTime(2026, 4, 1).weekStart(firstWeekday: DateTime.sunday),
        DateTime(2026, 3, 29),
      );
    });
  });

  group('weekdayLettersFrom', () {
    test('Monday weeks read M T W T F S S', () {
      expect(weekdayLettersFrom(DateTime.monday), [
        'M',
        'T',
        'W',
        'T',
        'F',
        'S',
        'S',
      ]);
    });

    test('Sunday weeks start with the Sunday S', () {
      expect(weekdayLettersFrom(DateTime.sunday), [
        'S',
        'M',
        'T',
        'W',
        'T',
        'F',
        'S',
      ]);
    });

    test('Saturday weeks start with the Saturday S', () {
      expect(weekdayLettersFrom(DateTime.saturday), [
        'S',
        'S',
        'M',
        'T',
        'W',
        'T',
        'F',
      ]);
    });
  });
}
