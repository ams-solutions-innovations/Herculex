import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/features/sleep/domain/intelligence/personal_patterns.dart';

/// How sure the app is of something it noticed. A [hidden] claim is not shown.
enum Confidence { hidden, early, solid }

/// Days of data before anything is claimed.
const earlyPatternDays = 14;

/// Days of data before a claim is called solid.
const solidPatternDays = 42;

/// Different weeks the data has to fall in before a claim is solid, so one
/// old entry beside a recent burst does not count as a long history.
const solidPatternWeeks = 5;

/// The level for data that runs from [first] to [last], in calendar days.
Confidence confidenceForSpan(DateTime first, DateTime last) {
  final days = first.calendarDaysUntil(last);
  if (days < earlyPatternDays) return Confidence.hidden;
  return days < solidPatternDays ? Confidence.early : Confidence.solid;
}

/// The level for sessions running from [first] to [last]. None without both.
Confidence confidenceForSessions(DateTime? first, DateTime? last) =>
    first == null || last == null
    ? Confidence.hidden
    : confidenceForSpan(first, last);

/// How sure a pattern from the user's own nights is. One still emerging never
/// reads as solid.
Confidence patternConfidence(PersonalPattern p) {
  final (first, last) = (p.firstNightIso, p.lastNightIso);
  if (first == null || last == null) return Confidence.hidden;
  final span = confidenceForSpan(DateTime.parse(first), DateTime.parse(last));
  final established =
      p.strength == PatternStrength.consistent &&
      (p.exposedWeeks ?? 0) >= solidPatternWeeks;
  return span == Confidence.solid && !established ? Confidence.early : span;
}
