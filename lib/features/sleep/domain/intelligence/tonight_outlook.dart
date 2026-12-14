import 'dart:math' as math;

import 'package:herculex/features/sleep/domain/intelligence/day_exposure.dart';
import 'package:herculex/features/sleep/domain/intelligence/intelligence_params.dart';
import 'package:herculex/features/sleep/domain/intelligence/outlook_suggestions.dart';
import 'package:herculex/features/sleep/domain/intelligence/personal_patterns.dart';
import 'package:herculex/features/sleep/domain/intelligence/research_notes.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_debt.dart';

/// Most personal warnings shown for one evening.
const _maxExpected = 3;

/// What today's exposures mean for tonight: the user's own worse-direction
/// patterns, published findings for exposures with no pattern yet, and what
/// to do about it.
class TonightOutlook {
  const TonightOutlook({
    required this.exposuresToday,
    required this.expected,
    required this.research,
    required this.suggestedBedtime,
    required this.debtHours,
    required this.suggestions,
    this.usualWake,
  });

  final Set<DayExposure> exposuresToday;
  final List<PersonalPattern> expected;
  final List<ResearchNote> research;
  final DateTime? suggestedBedtime;
  final double debtHours;
  final List<OutlookSuggestion> suggestions;

  /// When the user usually wakes tomorrow, if known.
  final DateTime? usualWake;

  /// Nothing to warn about or suggest. The bedtime alone does not make an
  /// outlook: the page already shows it with the sleep debt.
  bool get isEmpty =>
      expected.isEmpty && research.isEmpty && suggestions.isEmpty;
}

/// Spec §4. [usualWakeTomorrow] and [usualBedtime] are clock times on the
/// dates they apply to; the suggested bedtime is null when the usual wake is
/// unknown.
TonightOutlook buildTonightOutlook({
  required Set<DayExposure> exposuresToday,
  required List<PersonalPattern> patterns,
  required SleepDebtResult debt,
  required double needHours,
  required DateTime? usualWakeTomorrow,
  required DateTime? usualBedtime,
  required bool use24h,
}) {
  final expected = [
    for (final p in patterns)
      if (exposuresToday.contains(p.exposure) && p.isWorse) p,
  ]..sort((a, b) => b.effectMads.abs().compareTo(a.effectMads.abs()));

  // A note stands in only while the user has no pattern, of either
  // direction, for the exposures it speaks to.
  final withPattern = {for (final p in patterns) p.exposure};
  final research = [
    for (final note in researchNotes)
      if (note.exposures.any(exposuresToday.contains) &&
          !note.exposures.any(
            (e) => exposuresToday.contains(e) && withPattern.contains(e),
          ))
        note,
  ];

  return TonightOutlook(
    exposuresToday: exposuresToday,
    expected: expected.take(_maxExpected).toList(),
    research: research,
    suggestedBedtime: usualWakeTomorrow == null
        ? null
        : suggestedBedtime(
            usualWake: usualWakeTomorrow,
            needHours: needHours,
            debtHours: debt.debtHours,
          ),
    debtHours: debt.debtHours,
    usualWake: usualWakeTomorrow,
    suggestions: suggestionsFor(
      exposuresToday,
      usualBedtime: usualBedtime,
      use24h: use24h,
    ),
  );
}

/// `usual wake − need − min(debt, 1 h) − 15 min`, to the nearest 5 minutes.
DateTime suggestedBedtime({
  required DateTime usualWake,
  required double needHours,
  required double debtHours,
}) {
  final repay = math.min(
    math.max(debtHours, 0),
    SleepIntelligenceParams.outlookMaxDebtRepayHours,
  );
  final minutes =
      ((needHours + repay) * 60).round() +
      SleepIntelligenceParams.outlookLatencyMin;
  final exact = usualWake.subtract(Duration(minutes: minutes));
  final rounded = (exact.minute / 5).round() * 5;
  return DateTime(
    exact.year,
    exact.month,
    exact.day,
    exact.hour,
  ).add(Duration(minutes: rounded));
}
