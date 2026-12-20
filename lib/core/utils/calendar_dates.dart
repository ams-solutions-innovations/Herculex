/// Calendar-day arithmetic that survives daylight-saving changes.
///
/// `d.add(const Duration(days: 1))` adds 24 *hours*. Across a DST change a
/// local day is 23 or 25 hours long, so local midnight plus "one day" lands on
/// 23:00 the same day or 01:00 the next — and any code that then looks the
/// result up as a date key (`DateTime(y, m, d)`), formats it, or compares it
/// with `==` gets the wrong day. Likewise `b.difference(a).inDays` between two
/// local midnights comes out one short across the spring change (`23h`
/// truncates to 0 days).
///
/// Twice a year that broke streaks, dropped chart days and lost the last cell
/// of the March calendar grid. Use these instead of `Duration(days: n)` for
/// anything that means "calendar days".
extension CalendarDateMath on DateTime {
  /// The same wall-clock time [days] calendar days later (earlier when
  /// negative). Keeps UTC values in UTC, where every day is 24 hours anyway.
  DateTime addDays(int days) => isUtc
      ? DateTime.utc(
          year,
          month,
          day + days,
          hour,
          minute,
          second,
          millisecond,
          microsecond,
        )
      : DateTime(
          year,
          month,
          day + days,
          hour,
          minute,
          second,
          millisecond,
          microsecond,
        );

  /// Midnight at the start of this date, in the same zone.
  DateTime get dateOnly =>
      isUtc ? DateTime.utc(year, month, day) : DateTime(year, month, day);

  /// Midnight on the first day of this date's week, where a week starts on
  /// [firstWeekday] (a [DateTime] weekday: `DateTime.monday` … `sunday`).
  DateTime weekStart({int firstWeekday = DateTime.monday}) =>
      dateOnly.addDays(-((weekday - firstWeekday) % 7));

  /// Whole calendar days from this date to [other]'s date, ignoring the time
  /// of day: negative when [other] is earlier.
  int calendarDaysUntil(DateTime other) => DateTime.utc(
    other.year,
    other.month,
    other.day,
  ).difference(DateTime.utc(year, month, day)).inDays;
}

const _mondayFirstLetters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

/// One-letter weekday headers for a week that starts on [firstWeekday] (a
/// [DateTime] weekday, Monday = 1): `M T W T F S S` for Monday, `S M T W T F S`
/// for Sunday.
List<String> weekdayLettersFrom(int firstWeekday) => [
  for (var i = 0; i < 7; i++)
    _mondayFirstLetters[(firstWeekday - DateTime.monday + i) % 7],
];
