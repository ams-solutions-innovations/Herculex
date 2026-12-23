import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/core/utils/evidence_stretch.dart';
import 'package:herculex/features/sleep/domain/intelligence/personal_patterns.dart';

export 'package:herculex/core/utils/evidence_stretch.dart'
    show solidPatternDays, solidPatternWeeks;

/// How sure the app is of something it noticed. A [hidden] claim is not shown.
enum Confidence { hidden, early, solid }

/// Days of data before anything is claimed.
const earlyPatternDays = 14;

/// Fewest sessions before a chart reads a link into them.
const minLinkSessions = 3;

/// The level for data that runs from [first] to [last], in calendar days.
Confidence confidenceForSpan(DateTime first, DateTime last) {
  final days = first.calendarDaysUntil(last);
  if (days < earlyPatternDays) return Confidence.hidden;
  return days < solidPatternDays ? Confidence.early : Confidence.solid;
}

/// The level for entries on [days]. Solid also needs them to run unbroken.
Confidence confidenceForDays(Iterable<DateTime> days) {
  final sorted = [...days]..sort();
  if (sorted.isEmpty) return Confidence.hidden;
  final level = confidenceForSpan(sorted.first, sorted.last);
  return level == Confidence.solid && !hasSolidStretch(sorted)
      ? Confidence.early
      : level;
}

/// The level for a link read into sessions on [days].
Confidence confidenceForSessions(Iterable<DateTime> days) =>
    days.length < minLinkSessions ? Confidence.hidden : confidenceForDays(days);

/// How sure a pattern from the user's own nights is. One still emerging never
/// reads as solid.
Confidence patternConfidence(PersonalPattern p) {
  final (first, last) = (p.firstNightIso, p.lastNightIso);
  if (first == null || last == null) return Confidence.hidden;
  final span = confidenceForSpan(DateTime.parse(first), DateTime.parse(last));
  final established =
      p.strength == PatternStrength.consistent && p.solidStretch;
  return span == Confidence.solid && !established ? Confidence.early : span;
}
