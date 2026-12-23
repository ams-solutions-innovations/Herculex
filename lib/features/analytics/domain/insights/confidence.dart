import 'package:herculex/core/utils/calendar_dates.dart';

/// How sure the app is of something it noticed. A [hidden] claim is not shown.
enum Confidence { hidden, early, solid }

/// Days of data before anything is claimed.
const earlyPatternDays = 14;

/// Days of data before a claim is called solid.
const solidPatternDays = 42;

/// The level for data that runs from [first] to [last], in calendar days.
Confidence confidenceForSpan(DateTime first, DateTime last) {
  final days = first.calendarDaysUntil(last);
  if (days < earlyPatternDays) return Confidence.hidden;
  return days < solidPatternDays ? Confidence.early : Confidence.solid;
}
