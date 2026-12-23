/// How much unbroken history it takes before something is called solid.
library;

import 'package:herculex/core/utils/calendar_dates.dart';

/// Days of data before a claim is called solid.
const solidPatternDays = 42;

/// Different weeks the data has to fall in before a claim is solid.
const solidPatternWeeks = 5;

/// A gap longer than this breaks a stretch of entries.
const evidenceGapDays = 21;

/// Whether [days] hold one unbroken stretch long enough to call a claim solid.
/// Counting only the first and last date, or the weeks seen, would let one old
/// entry beside a recent burst pass for a long history.
bool hasSolidStretch(Iterable<DateTime> days) {
  final sorted = [...days]..sort();
  var start = 0;
  final weeks = <int>{};
  for (var i = 0; i < sorted.length; i++) {
    if (i > 0 && sorted[i - 1].calendarDaysUntil(sorted[i]) > evidenceGapDays) {
      start = i;
      weeks.clear();
    }
    final into = sorted[start].calendarDaysUntil(sorted[i]);
    weeks.add(into ~/ 7);
    if (into >= solidPatternDays && weeks.length >= solidPatternWeeks) {
      return true;
    }
  }
  return false;
}
