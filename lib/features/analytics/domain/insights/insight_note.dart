/// Something the app noticed, in one shape for trends and patterns: one
/// sentence, the numbers behind it and how sure it is. The words are all
/// written here, and a link is never written as a cause.
library;

import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_inputs.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_models.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_trend_text.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_trends.dart';
import 'package:herculex/features/analytics/domain/insights/confidence.dart';
import 'package:herculex/features/analytics/domain/insights/sleep_lift_link.dart';
import 'package:herculex/features/sleep/domain/intelligence/personal_patterns.dart';
import 'package:herculex/features/sleep/domain/sleep_duration_format.dart';

/// Which tile a note wears.
enum InsightArea { sleep, training, food, body }

typedef InsightRow = ({String label, String value});
typedef InsightBar = ({String label, double value, String text});

/// How far back a trend's evidence is counted.
const _evidenceDays = 91;

class InsightNote {
  const InsightNote({
    required this.id,
    required this.area,
    required this.title,
    required this.sentence,
    required this.confidence,
    required this.evidence,
    required this.rows,
    this.bars = const [],
    this.trendKey,
  });

  final String id;
  final String title;
  final String sentence;

  /// How much data stands behind it, "3 weeks, 4 nights after alcohol".
  final String evidence;
  final InsightArea area;
  final Confidence confidence;
  final List<InsightRow> rows;
  final List<InsightBar> bars;

  /// The chart this note reads, for a trend.
  final String? trendKey;

  String? get badge => confidence == Confidence.early ? 'Early pattern' : null;

  String get howSure =>
      'How sure: '
      '${confidence == Confidence.solid ? 'solid' : 'early pattern'}'
      ' · $evidence';
}

/// The notes of the Insights page: its pattern cards, and one per trend row
/// by [TrendSource.key].
typedef InsightNotes = ({
  List<InsightNote> patterns,
  Map<String, InsightNote> trends,
});

/// More cards than this and the page reads like a report.
const _maxPatterns = 3;

InsightNotes composeInsightNotes({
  required DailyBriefInputs inputs,
  required List<TrendRead> trends,
  required List<PersonalPattern> patterns,
}) {
  final link = findSleepLiftLink(
    lifts: inputs.lifts,
    nights: inputs.sleep?.nights ?? const [],
    now: inputs.now,
  );
  // Solid before early, then by the size of the effect.
  final ranked = [...patterns]
    ..sort((a, b) {
      final solidA = patternConfidence(a) == Confidence.solid;
      final solidB = patternConfidence(b) == Confidence.solid;
      if (solidA != solidB) return solidA ? -1 : 1;
      return b.effectMads.abs().compareTo(a.effectMads.abs());
    });
  return (
    patterns: [
      if (link != null) liftNote(link, inputs.unit),
      for (final p in ranked) ?patternNote(p),
    ].take(_maxPatterns).toList(),
    trends: {
      for (final read in trends) read.source.key: trendNote(read, inputs.now),
    },
  );
}

/// "3 weeks" for a span of [days].
String weeksLabel(int days) {
  final weeks = (days / 7).round();
  return weeks == 1 ? '1 week' : '$weeks weeks';
}

/// Null while the pattern has under two weeks behind it.
InsightNote? patternNote(PersonalPattern p) {
  final confidence = patternConfidence(p);
  final (first, last) = (p.firstNightIso, p.lastNightIso);
  if (confidence == Confidence.hidden || first == null || last == null) {
    return null;
  }
  final outcome = p.outcome;
  final phrase = p.exposure.phrase;
  final word = switch (outcome) {
    PatternOutcome.totalSleep ||
    PatternOutcome.deep ||
    PatternOutcome.rem => p.delta < 0 ? 'shorter' : 'longer',
    PatternOutcome.awake => p.delta > 0 ? 'longer' : 'shorter',
    PatternOutcome.bedtime => p.delta > 0 ? 'later' : 'earlier',
    PatternOutcome.sleepingHr ||
    PatternOutcome.hrv => p.delta > 0 ? 'higher' : 'lower',
  };
  InsightBar bar(String label, double value) =>
      (label: label, value: value.abs(), text: _value(outcome, value));
  final bars = [
    bar('After $phrase', p.medianWith),
    bar('Other nights', p.medianWithout),
  ];
  final days = DateTime.parse(first).calendarDaysUntil(DateTime.parse(last));
  return InsightNote(
    id: 'sleep-${p.exposure.name}-${outcome.name}',
    area: InsightArea.sleep,
    title: '${p.exposure.label} → ${outcome.label}',
    sentence:
        'Your ${outcome.label} was ${p.delta.abs().round()} ${outcome.unit} '
        '$word on nights after $phrase.',
    confidence: confidence,
    evidence: '${weeksLabel(days)}, ${p.nWith} nights after $phrase',
    rows: [for (final b in bars) (label: b.label, value: b.text)],
    bars: bars,
  );
}

/// A night's value in the outcome's own words. Bedtime is stored as minutes
/// from the usual bedtime.
String _value(PatternOutcome outcome, double value) {
  final rounded = value.round();
  return switch (outcome) {
    PatternOutcome.bedtime =>
      rounded == 0
          ? 'usual time'
          : '${rounded.abs()} min ${rounded > 0 ? 'later' : 'earlier'}',
    PatternOutcome.totalSleep ||
    PatternOutcome.deep ||
    PatternOutcome.rem => formatSleepMinutes(rounded),
    _ => '$rounded ${outcome.unit}',
  };
}

InsightNote trendNote(TrendRead read, DateTime now) {
  final source = read.source;
  final from = now.dateOnly.addDays(-_evidenceDays);
  final days = [
    for (final p in source.points)
      if (!p.date.isBefore(from) && !p.date.isAfter(now)) p.date,
  ]..sort();
  var span = 0;
  var confidence = Confidence.hidden;
  if (days.isNotEmpty) {
    span = days.first.calendarDaysUntil(days.last);
    confidence = confidenceForSpan(days.first, days.last);
    final weeks = {for (final d in days) days.first.calendarDaysUntil(d) ~/ 7};
    if (confidence == Confidence.solid && weeks.length < solidPatternWeeks) {
      confidence = Confidence.early;
    }
  }
  final entries = days.length == 1 ? '1 entry' : '${days.length} entries';
  return InsightNote(
    id: 'trend-${source.key}',
    area: switch (source.kind) {
      TrendKind.weight || TrendKind.restingHr => InsightArea.body,
      TrendKind.lift => InsightArea.training,
      TrendKind.sleep => InsightArea.sleep,
      TrendKind.protein => InsightArea.food,
    },
    title: source.label,
    sentence: trendMeaning(read),
    confidence: confidence,
    evidence: '${weeksLabel(span)}, $entries',
    rows: [
      (label: 'Now', value: source.format(read.latest)),
      (
        label: 'Change over ${read.range.label}',
        value: source.formatChange(read.change),
      ),
      (label: 'Per week', value: source.formatPace(read.perWeek)),
    ],
    trendKey: source.key,
  );
}
