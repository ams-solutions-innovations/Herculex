import 'dart:math' as math;

import 'package:herculex/features/sleep/domain/intelligence/day_exposure.dart';
import 'package:herculex/features/sleep/domain/intelligence/hrv_trend.dart';
import 'package:herculex/features/sleep/domain/intelligence/intelligence_params.dart';
import 'package:herculex/features/sleep/domain/intelligence/metric_deviation.dart';
import 'package:herculex/features/sleep/domain/intelligence/night_features.dart';
import 'package:herculex/features/sleep/domain/intelligence/outlook_suggestions.dart';
import 'package:herculex/features/sleep/domain/intelligence/personal_patterns.dart';
import 'package:herculex/features/sleep/domain/intelligence/research_notes.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_debt.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_insight.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_rhythm.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_trial.dart';
import 'package:herculex/features/sleep/domain/intelligence/strain_assessment.dart';

// Priorities: higher shows first.
const _strainPriority = 90;
const _persistentStrainPriority = 100;
const _lastNightPriority = 70;
const _bigDebtPriority = 80;
const _smallDebtPriority = 60;
const _hrvBelowPriority = 65;
const _hrvAbovePriority = 40;
const _patternPriority = 60;
const _patternYesterdayPriority = 75;
const _rhythmPriority = 50;
const _trialRunningPriority = 85;
const _trialDonePriority = 95;
const _trialAbandonedPriority = 70;
const _calibratingPriority = 10;

/// Debt of at least this many hours is the bigger kind (heuristic).
const _bigDebtHours = 2.0;

/// Debt at or below this is not worth a card (heuristic).
const _minDebtHours = 0.5;

/// Bedtime spread, in minutes, from which timing is called irregular, and
/// the weekend shift, in minutes, from which it is called out (heuristics).
const _irregularBedtimeSdMin = 45.0;
const _weekendShiftMin = 60.0;

/// The vitals the calibrating notice speaks of.
const _calibratingMetrics = {
  SleepMetric.sleepingHr,
  SleepMetric.hrv,
  SleepMetric.respRate,
};

class _MetricCopy {
  const _MetricCopy(this.label, this.unit, this.decimals);

  final String label;
  final String unit;
  final int decimals;
}

const _metricCopy = {
  SleepMetric.totalSleep: _MetricCopy('Total sleep', 'h', 1),
  SleepMetric.awake: _MetricCopy('Time awake', 'min', 0),
  SleepMetric.sleepingHr: _MetricCopy('Sleeping heart rate', 'bpm', 0),
  SleepMetric.lowestHr: _MetricCopy('Lowest heart rate', 'bpm', 0),
  SleepMetric.hrv: _MetricCopy('HRV', 'ms', 0),
  SleepMetric.respRate: _MetricCopy('Breathing rate', 'breaths/min', 1),
  SleepMetric.spo2: _MetricCopy('Blood oxygen', '%', 1),
  SleepMetric.temperature: _MetricCopy('Skin temperature', '°C', 1),
};

/// A metric's stored value in the unit it is written in: hours for total
/// sleep, milliseconds for HRV (stored as ln-ms).
double _shown(SleepMetric m, double v) => switch (m) {
  SleepMetric.totalSleep => v / 60,
  SleepMetric.hrv => math.exp(v),
  _ => v,
};

String _number(SleepMetric m, double v) =>
    _shown(m, v).toStringAsFixed(_metricCopy[m]!.decimals);

String _range(MetricDeviation d) {
  final r = d.usualRange!;
  return '${_number(d.metric, r.low)}–${_number(d.metric, r.high)} '
      '${_metricCopy[d.metric]!.unit}';
}

String _value(MetricDeviation d) =>
    '${_number(d.metric, d.value!)} ${_metricCopy[d.metric]!.unit}';

const _systemLabel = {
  StrainSystem.cardiac: 'heart rate/HRV',
  StrainSystem.respiratory: 'breathing',
  StrainSystem.thermal: 'skin temperature',
};

String _sentenceCase(String s) => s[0].toUpperCase() + s.substring(1);

String _list(List<String> items) => items.length <= 1
    ? items.join()
    : '${items.sublist(0, items.length - 1).join(', ')} and ${items.last}';

String _hours(double hours) => hours.toStringAsFixed(1);

/// Everything worth saying about the night [night], most important first.
///
/// Wording follows spec §5: numbers are stated as measured, patterns as
/// differences in the user's own nights, and strain only as a possibility.
/// [usualBedtimeMinute] anchors the caffeine cut-off in suggestions.
List<SleepInsight> composeInsights({
  required NightFeatures? night,
  required List<MetricDeviation> deviations,
  required StrainAssessment strain,
  required HrvTrend hrv,
  required SleepRhythm rhythm,
  required SleepDebtResult debt,
  required List<PersonalPattern> patterns,
  required Set<DayExposure> dayBefore,
  required double needHours,
  required bool use24h,
  TrialProgress? trial,
}) {
  final usualBedtime = rhythm.usualBedtimeMinute == null
      ? null
      : DateTime(2000, 1, 1, 0, rhythm.usualBedtimeMinute!);
  final insights = <SleepInsight>[
    ..._strain(strain),
    if (night != null) ..._lastNight(deviations),
    ..._debt(debt),
    ..._hrv(hrv),
    ..._patterns(patterns, dayBefore, usualBedtime, use24h),
    ..._rhythm(rhythm),
    if (trial != null) composeTrialInsight(trial),
    ..._calibrating(night, deviations),
  ];
  return insights..sort((a, b) {
    final byPriority = b.priority.compareTo(a.priority);
    return byPriority != 0 ? byPriority : a.id.compareTo(b.id);
  });
}

List<SleepInsight> _strain(StrainAssessment s) {
  if (s.level != StrainLevel.strain && s.level != StrainLevel.persistent) {
    return const [];
  }
  final persistent = s.level == StrainLevel.persistent;
  final systems = [
    for (final system in StrainSystem.values)
      if (s.systems.contains(system)) _systemLabel[system]!,
  ];
  final contributors = [
    for (final e in DayExposure.values)
      if (s.possibleContributors.contains(e)) e.label.toLowerCase(),
  ];
  final body = StringBuffer(
    '${_sentenceCase(_list(systems))} moved away from your usual together '
    'last night.',
  );
  if (persistent) {
    body.write(
      ' This is night ${s.strainNightsInWindow} of the last '
      '${SleepIntelligenceParams.persistenceWindow}.',
    );
  }
  if (contributors.isNotEmpty) {
    body.write(' Yesterday: ${contributors.join(', ')}.');
  } else if (persistent) {
    body.write(
      ' If you also feel run down, it may be the start of a cold; an easy '
      'day costs little.',
    );
  }
  return [
    SleepInsight(
      id: 'strain',
      kind: InsightKind.strain,
      certainty: InsightCertainty.possibility,
      priority: persistent ? _persistentStrainPriority : _strainPriority,
      title: 'Your body worked harder overnight',
      body: body.toString(),
      evidence: [
        for (final d in s.drivers)
          '${_metricCopy[d.metric]!.label} ${_value(d)}, usual ${_range(d)}',
      ],
      suggestion: "Keep today's training easy and protect tonight's sleep.",
      research: researchNoteById('strain'),
    ),
  ];
}

List<SleepInsight> _lastNight(List<MetricDeviation> deviations) => [
  for (final d in deviations)
    if (d.isOff)
      SleepInsight(
        id: 'lastNight-${d.metric.name}',
        kind: InsightKind.lastNight,
        certainty: InsightCertainty.measured,
        priority: _lastNightPriority,
        title:
            '${_metricCopy[d.metric]!.label} ran '
            '${d.status == DeviationStatus.high ? 'high' : 'low'}',
        body: '${_value(d)} vs your usual ${_range(d)}.',
      ),
];

List<SleepInsight> _debt(SleepDebtResult debt) {
  if (debt.debtHours <= _minDebtHours) return const [];
  final up =
      _hours(debt.debtHoursWeekAgo) != _hours(debt.debtHours) &&
          debt.debtHoursWeekAgo < debt.debtHours
      ? ', up from ${_hours(debt.debtHoursWeekAgo)} h a week ago'
      : '';
  return [
    SleepInsight(
      id: 'debt',
      kind: InsightKind.debt,
      certainty: InsightCertainty.measured,
      priority: debt.debtHours >= _bigDebtHours
          ? _bigDebtPriority
          : _smallDebtPriority,
      title: 'About ${_hours(debt.debtHours)} h of sleep debt',
      body:
          'Built over the last ${SleepIntelligenceParams.debtWindowNights} '
          'nights$up.',
      suggestion:
          'A few nights of 30–45 extra minutes clear it faster than one long '
          'lie-in.',
      research: researchNoteById('debt'),
    ),
  ];
}

List<SleepInsight> _hrv(HrvTrend hrv) {
  final String? body = switch (hrv.status) {
    HrvTrendStatus.belowRangeNarrowing =>
      'Your 7-night HRV average is below your normal range and unusually '
          'steady. In athletes this often goes with accumulated fatigue.',
    HrvTrendStatus.belowRangeUnstable =>
      'Your 7-night HRV average is below your normal range and swinging more '
          'than usual, which often follows late nights, alcohol, travel or '
          'getting ill.',
    HrvTrendStatus.belowRange =>
      'Your 7-night HRV average is below your normal range.',
    HrvTrendStatus.aboveRange =>
      'Your 7-night HRV average is above your normal range, often a sign '
          'training is landing well.',
    HrvTrendStatus.insufficient || HrvTrendStatus.withinRange => null,
  };
  if (body == null) return const [];
  final above = hrv.status == HrvTrendStatus.aboveRange;
  return [
    SleepInsight(
      id: 'hrvTrend',
      kind: InsightKind.hrvTrend,
      certainty: InsightCertainty.pattern,
      priority: above ? _hrvAbovePriority : _hrvBelowPriority,
      title: above
          ? 'HRV is above your normal range'
          : 'HRV is below your normal range',
      body: body,
      evidence: [
        if (hrv.rollingMs != null && hrv.bandLowMs != null)
          '7-night average ${hrv.rollingMs!.round()} ms, usual '
              '${hrv.bandLowMs!.round()}–${hrv.bandHighMs!.round()} ms',
      ],
      suggestion: above ? null : 'Consider a lighter few days.',
    ),
  ];
}

List<SleepInsight> _patterns(
  List<PersonalPattern> patterns,
  Set<DayExposure> dayBefore,
  DateTime? usualBedtime,
  bool use24h,
) => [
  for (final p in patterns)
    _pattern(p, dayBefore.contains(p.exposure), usualBedtime, use24h),
];

SleepInsight _pattern(
  PersonalPattern p,
  bool yesterday,
  DateTime? usualBedtime,
  bool use24h,
) {
  final direction = patternDirection(p);
  final body = StringBuffer(
    'On your ${p.nWith} nights after ${p.exposure.phrase}, your '
    '${p.outcome.label} was ${p.delta.abs().round()} ${p.outcome.unit} '
    '$direction than on your other nights (${p.nOnEffectSide} of '
    '${p.nWith}).',
  );
  if (p.outcome.isEstimate) body.write(' Stage numbers are estimates.');
  return SleepInsight(
    id: patternInsightId(p),
    kind: InsightKind.pattern,
    certainty: InsightCertainty.pattern,
    priority: yesterday ? _patternYesterdayPriority : _patternPriority,
    title: '${p.exposure.label} and your ${p.outcome.label}',
    body: body.toString(),
    evidence: [
      'Median ${p.medianWith.round()} ${p.outcome.unit} after, '
          '${p.medianWithout.round()} ${p.outcome.unit} on your other nights',
    ],
    // Advice only where the user's own nights point to a cost.
    suggestion: p.isWorse
        ? nextTimeSuggestionFor(
            p.exposure,
            usualBedtime: usualBedtime,
            use24h: use24h,
          )
        : null,
    trialExposure: p.isWorse ? p.exposure : null,
  );
}

List<SleepInsight> _rhythm(SleepRhythm r) {
  final regularity = researchNoteById('regularity');
  final sd = r.bedtimeSdMin;
  final shift = r.weekendShiftMin;
  return [
    if (sd != null && sd >= _irregularBedtimeSdMin)
      SleepInsight(
        id: 'rhythm-bedtime',
        kind: InsightKind.rhythm,
        certainty: InsightCertainty.measured,
        priority: _rhythmPriority,
        title: 'Your bedtime has been moving',
        body:
            'Your bedtime moved by about ±${sd.round()} min over the last two '
            'weeks.',
        suggestion: 'Keep bedtime within 30 minutes, weekends included.',
        research: regularity,
      ),
    if (shift != null && shift >= _weekendShiftMin)
      SleepInsight(
        id: 'rhythm-weekend',
        kind: InsightKind.rhythm,
        certainty: InsightCertainty.measured,
        priority: _rhythmPriority,
        title: 'Weekend sleep sits apart from weekdays',
        body:
            'Your weekend sleep is shifted by about ${_hours(shift / 60)} h '
            'compared with weekdays.',
        research: regularity,
      ),
  ];
}

List<SleepInsight> _calibrating(
  NightFeatures? night,
  List<MetricDeviation> deviations,
) {
  if (night == null) return const [];
  final waiting = [
    for (final d in deviations)
      if (d.status == DeviationStatus.calibrating &&
          _calibratingMetrics.contains(d.metric))
        d.nightsUntilReady,
  ];
  if (waiting.isEmpty) return const [];
  final nights = waiting.reduce(math.max);
  return [
    SleepInsight(
      id: 'calibrating',
      kind: InsightKind.calibrating,
      certainty: InsightCertainty.measured,
      priority: _calibratingPriority,
      title: 'Learning your normal',
      body:
          'Learning your normal: $nights more nights before heart rate, HRV '
          'and breathing are judged.',
    ),
  ];
}

// ── Shared with the sleep page ──────────────────────────────────────────────

/// The id of the insight written for [p], so a card showing the pattern can
/// find its sentence.
String patternInsightId(PersonalPattern p) =>
    'pattern-${p.exposure.name}-${p.outcome.name}';

/// The metric's name as the page writes it.
String metricLabel(SleepMetric m) => _metricCopy[m]!.label;

/// A stored metric value in the unit the page shows (hours for total sleep,
/// ms for HRV, which is stored as ln-ms).
double metricShownValue(SleepMetric m, double stored) => _shown(m, stored);

/// The night's value with its unit, `58 ms`.
String metricValueText(MetricDeviation d) => _value(d);

/// The user's usual range with its unit, `52–64 ms`.
String metricRangeText(MetricDeviation d) => _range(d);

/// How the user's nights after the pattern's exposure differ: `later` or
/// `earlier` for bedtime, `higher` or `lower` for everything else (D13).
String patternDirection(PersonalPattern p) =>
    p.outcome == PatternOutcome.bedtime
    ? (p.delta > 0 ? 'later' : 'earlier')
    : (p.delta > 0 ? 'higher' : 'lower');

/// One sentence about what the user's own nights say about an evening like
/// today's, for the outlook card and the evening notification.
String expectedPatternLine(PersonalPattern p) =>
    'After ${p.exposure.phrase}, your ${p.outcome.label} has been about '
    '${p.delta.abs().round()} ${p.outcome.unit} ${patternDirection(p)} '
    '(${p.nOnEffectSide} of ${p.nWith} nights).';

// ── Trials ──────────────────────────────────────────────────────────────────

/// What a "try it for 10 nights" trial has to say: which night it is, what
/// changed, or why it stopped (spec §7). Differences are written as
/// differences between the user's own nights, never as an effect.
SleepInsight composeTrialInsight(TrialProgress progress) {
  final trial = progress.trial;
  final result = progress.result;
  final phrase = trial.avoid.phrase;
  final outcome = trial.outcome;

  switch (result.status) {
    case TrialStatus.running:
      return SleepInsight(
        id: 'trial',
        kind: InsightKind.trial,
        certainty: InsightCertainty.measured,
        priority: _trialRunningPriority,
        title: 'Your ${trial.nights}-night trial',
        body: result.nightsDone == 0
            ? 'Starts soon: no $phrase for ${trial.nights} nights.'
            : 'Trial: no $phrase, night ${result.nightsDone} of '
                  '${trial.nights}.',
        evidence: [
          if (result.nightsDone > 0)
            'Kept ${result.nightsKept} of ${result.nightsDone} nights so far.',
        ],
      );
    case TrialStatus.abandoned:
      return SleepInsight(
        id: 'trial',
        kind: InsightKind.trial,
        certainty: InsightCertainty.measured,
        priority: _trialAbandonedPriority,
        title: 'Your trial ended early',
        body:
            'Only ${result.nightsKept} of ${trial.nights} nights were '
            'without $phrase, too few to compare.',
      );
    case TrialStatus.done:
      final delta = result.delta;
      final kept = result.nightsKept;
      final lead =
          'Over $kept ${kept == 1 ? 'night' : 'nights'} without $phrase, your '
          '${outcome.label} was';
      final String body;
      if (delta == null) {
        body =
            'Over $kept ${kept == 1 ? 'night' : 'nights'} without $phrase, '
            'there were not enough recorded nights to compare.';
      } else if (delta.abs().round() == 0) {
        body = '$lead about the same as the 4 weeks before.';
      } else {
        body =
            '$lead ${delta.abs().round()} ${outcome.unit} '
            '${_trialDirection(outcome, delta)} than the 4 weeks before.';
      }
      return SleepInsight(
        id: 'trial',
        kind: InsightKind.trial,
        certainty: InsightCertainty.pattern,
        priority: _trialDonePriority,
        title: 'Your trial results',
        body: body,
        evidence: [
          // Bedtime medians are minutes from the usual bedtime: no meaning
          // on their own.
          if (delta != null && outcome != PatternOutcome.bedtime)
            'Median ${result.medianDuring!.round()} ${outcome.unit} on those '
                'nights, ${result.medianBefore!.round()} ${outcome.unit} in '
                'the 4 weeks before',
          if (delta != null)
            'A trial this short is a small sample, and other things may '
                'have changed too.',
          if (outcome.isEstimate) 'Stage numbers are estimates.',
        ],
      );
  }
}

/// `better`/`worse` for what the user would want more or less of, and
/// `later`/`earlier` for bedtime, which has no better side.
String _trialDirection(PatternOutcome outcome, double delta) {
  if (outcome == PatternOutcome.bedtime) return delta > 0 ? 'later' : 'earlier';
  final improved = outcome.higherIsBetter ? delta > 0 : delta < 0;
  return improved ? 'better' : 'worse';
}
