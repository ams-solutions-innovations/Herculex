import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/hx_sheet.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/sleep/domain/intelligence/intelligence_params.dart';
import 'package:herculex/features/sleep/domain/intelligence/metric_deviation.dart';
import 'package:herculex/features/sleep/domain/intelligence/research_notes.dart';
import 'package:herculex/features/sleep/domain/intelligence/robust_stats.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_insight.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_insight_composer.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_intelligence_report.dart';
import 'package:herculex/features/sleep/domain/sleep_duration_format.dart';
import 'package:herculex/features/sleep/domain/sleep_score_engine.dart';
import 'package:herculex/features/sleep/domain/sleep_weightlifting_impact.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_hrv_explainer.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_section_title.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_vitals_card.dart';

/// The reasons behind what the page said: what was measured against the
/// user's usual, how sure that is, and the research behind it.
class SleepWhySheet extends StatelessWidget {
  const SleepWhySheet._({
    required this.title,
    required this.certainty,
    this.subtitle,
    this.summary,
    this.evidence = const [],
    this.deviations = const [],
    this.deepMinutes,
    this.usualDeep,
    this.score,
    this.meaning,
    this.research = const [],
    this.explainHrv = false,
  });

  /// Why the night's verdict reads the way it does.
  factory SleepWhySheet.night({
    required SleepWeightliftingImpact impact,
    SleepIntelligenceReport? report,
    SleepRecoveryScore? score,
    double? deepMinutes,
    RobustBaseline? usualDeep,
  }) {
    final rows = _shownRows(report?.deviations ?? const []);
    final heart = rows.any((d) => _heartMetrics.contains(d.metric));
    final short =
        impact.readinessLevel == LiftingReadinessLevel.cautious ||
        impact.readinessLevel == LiftingReadinessLevel.compromised;
    return SleepWhySheet._(
      title: switch (impact.readinessLevel) {
        LiftingReadinessLevel.peak ||
        LiftingReadinessLevel.normal => "Why we said you're recovered",
        LiftingReadinessLevel.cautious => 'Why we said to ease back',
        LiftingReadinessLevel.compromised => 'Why we said to go easy',
      },
      certainty: InsightCertainty.measured,
      deviations: rows,
      deepMinutes: deepMinutes,
      usualDeep: usualDeep,
      score: score,
      meaning:
          '${impact.alertnessExplanation} ${impact.muscleRepairExplanation}',
      research: {
        for (final i in report?.insights ?? const <SleepInsight>[]) ?i.research,
        if (heart) researchNoteById('strain'),
        if (short) researchNoteById('debt'),
      }.toList(),
      explainHrv: rows.any((d) => d.metric == SleepMetric.hrv),
    );
  }

  /// The research behind one number on the page.
  factory SleepWhySheet.research({
    required String subtitle,
    required ResearchNote note,
  }) => SleepWhySheet._(
    title: 'Why it matters',
    subtitle: subtitle,
    certainty: InsightCertainty.measured,
    research: [note],
  );

  /// Why one card under "What stood out" says what it says.
  factory SleepWhySheet.insight(SleepInsight insight) => SleepWhySheet._(
    title: 'Why we said this',
    subtitle: insight.title,
    certainty: insight.certainty,
    summary: insight.body,
    evidence: insight.evidence,
    research: [?insight.research],
    explainHrv:
        insight.kind == InsightKind.hrvTrend ||
        insight.kind == InsightKind.strain,
  );

  static Future<void> show(BuildContext context, SleepWhySheet sheet) =>
      HxSheet.show<void>(context, builder: (_) => sheet);

  final String title;
  final String? subtitle;
  final InsightCertainty certainty;
  final String? summary;
  final List<String> evidence;
  final List<MetricDeviation> deviations;
  final double? deepMinutes;
  final RobustBaseline? usualDeep;
  final SleepRecoveryScore? score;
  final String? meaning;
  final List<ResearchNote> research;
  final bool explainHrv;

  static const _heartMetrics = {
    SleepMetric.sleepingHr,
    SleepMetric.lowestHr,
    SleepMetric.hrv,
  };

  /// Sleep length, HRV and one heart rate always; anything else only when it
  /// is away from the usual, so the sheet stays short.
  static List<MetricDeviation> _shownRows(List<MetricDeviation> all) {
    final judged = {
      for (final d in all)
        if (d.value != null && d.usualRange != null) d.metric: d,
    };
    final heart = judged.containsKey(SleepMetric.lowestHr)
        ? SleepMetric.lowestHr
        : SleepMetric.sleepingHr;
    return [
      for (final m in [SleepMetric.totalSleep, SleepMetric.hrv, heart])
        ?judged[m],
      for (final m in [
        SleepMetric.awake,
        SleepMetric.respRate,
        SleepMetric.spo2,
        SleepMetric.temperature,
      ])
        if (judged[m] case final d? when d.isOff) d,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final body = theme.textTheme.bodyMedium?.copyWith(height: 1.4);
    final deep = deepMinutes;
    final usual = usualDeep;
    final contributions = score?.contributions ?? const [];
    final sawRows = <Widget>[
      for (final d in deviations) _MetricRow(deviation: d),
      if (deep != null && usual != null) _DeepRow(minutes: deep, usual: usual),
    ];

    Widget section(String label, List<Widget> children) => Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SleepSectionTitle(label),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );

    return HxSheet(
      title: title,
      subtitle: subtitle,
      initialSize: 0.85,
      trailing: IconButton(
        icon: const Icon(Icons.close_rounded),
        tooltip: 'Close',
        onPressed: () => Navigator.of(context).pop(),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 16),
          if (summary != null || evidence.isNotEmpty)
            section('WHAT WE SAW', [
              if (summary != null) Text(summary!, style: body),
              for (final line in evidence) ...[
                const SizedBox(height: 6),
                Text(line, style: body),
              ],
            ]),
          if (sawRows.isNotEmpty)
            section('WHAT WE SAW', [
              for (var i = 0; i < sawRows.length; i++) ...[
                if (i > 0) const SizedBox(height: 16),
                sawRows[i],
              ],
            ]),
          if (meaning != null)
            section('WHAT IT MEANS', [Text(meaning!, style: body)]),
          if (contributions.isNotEmpty)
            section('WHAT MADE THE SCORE', [
              for (final c in contributions) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(child: Text(c.label, style: body)),
                    Text(
                      '${c.points.round()} of ${c.max.round()}',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: HxRadius.pillAll,
                  child: LinearProgressIndicator(
                    value: c.max <= 0 ? 0 : (c.points / c.max).clamp(0.0, 1.0),
                    minHeight: 5,
                    color: hx.domainRecovery,
                    backgroundColor: hx.outlineVariant.withValues(alpha: 0.35),
                  ),
                ),
                const SizedBox(height: 10),
              ],
            ]),
          section('HOW SURE ARE WE?', [_HowSure(certainty)]),
          if (research.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 22),
              child: Material(
                type: MaterialType.transparency,
                child: ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: const EdgeInsets.only(bottom: 8),
                  expandedCrossAxisAlignment: CrossAxisAlignment.start,
                  shape: const Border(),
                  collapsedShape: const Border(),
                  title: Text(
                    'The science behind it',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  children: [
                    for (final note in research) ...[
                      Text(note.text, style: body),
                      const SizedBox(height: 2),
                      Text(
                        'Source: ${note.source}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: hx.onSurfaceVariant,
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                  ],
                ),
              ),
            ),
          if (explainHrv) const SleepHrvExplainer(),
        ],
      ),
    );
  }
}

/// One measured signal: its value, where it sits and the usual range.
class _SawRow extends StatelessWidget {
  const _SawRow({
    required this.label,
    required this.status,
    required this.statusColor,
    required this.value,
    required this.low,
    required this.high,
    required this.usualText,
  });

  final String label;
  final String status;
  final Color statusColor;
  final double value;
  final double low;
  final double high;
  final String usualText;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                label,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text(
              status,
              style: theme.textTheme.titleSmall?.copyWith(
                color: context.hxTextOn(statusColor),
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        SleepRangeBar(
          value: value,
          low: low,
          high: high,
          dotColor: statusColor,
        ),
        const SizedBox(height: 4),
        Text(
          usualText,
          style: theme.textTheme.bodySmall?.copyWith(
            color: hx.onSurfaceVariant,
            fontSize: 11,
          ),
        ),
      ],
    );
  }
}

String _statusWord(double value, double low, double high) => value > high
    ? 'Above usual'
    : value < low
    ? 'Below usual'
    : 'In range';

class _MetricRow extends StatelessWidget {
  const _MetricRow({required this.deviation});

  final MetricDeviation deviation;

  /// Whether being away from usual is good news; null when it is neither.
  static bool? _isGood(MetricDeviation d) => switch ((d.metric, d.status)) {
    (_, DeviationStatus.normal) => null,
    (
      SleepMetric.hrv || SleepMetric.totalSleep || SleepMetric.spo2,
      DeviationStatus.high,
    ) =>
      true,
    (
      SleepMetric.sleepingHr || SleepMetric.lowestHr || SleepMetric.awake,
      DeviationStatus.low,
    ) =>
      true,
    (SleepMetric.respRate || SleepMetric.temperature, DeviationStatus.low) =>
      null,
    _ => false,
  };

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final d = deviation;
    final asDuration = d.metric == SleepMetric.totalSleep;
    final value = metricShownValue(d.metric, d.value!);
    final low = metricShownValue(d.metric, d.usualRange!.low);
    final high = metricShownValue(d.metric, d.usualRange!.high);
    final shown = asDuration ? formatSleepDuration(value) : metricValueText(d);
    final range = asDuration
        ? '${formatSleepDuration(low)} – ${formatSleepDuration(high)}'
        : metricRangeText(d);
    final lowerIsBetter =
        d.metric == SleepMetric.lowestHr || d.metric == SleepMetric.sleepingHr;
    return _SawRow(
      label: '${metricLabel(d.metric)} $shown',
      status: _statusWord(value, low, high),
      statusColor: switch (_isGood(d)) {
        true => hx.success,
        false => hx.warning,
        null => hx.onSurface,
      },
      value: value,
      low: low,
      high: high,
      usualText:
          'Your usual: $range${lowerIsBetter ? ' · lower is better' : ''}',
    );
  }
}

class _DeepRow extends StatelessWidget {
  const _DeepRow({required this.minutes, required this.usual});

  final double minutes;
  final RobustBaseline usual;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final range = usual.usualRange(
      madFloor: SleepIntelligenceParams.stageMadFloorMin,
    );
    final status = _statusWord(minutes, range.low, range.high);
    return _SawRow(
      label: 'Deep sleep ${formatSleepMinutes(minutes.round())}',
      status: status,
      statusColor: minutes > range.high
          ? hx.success
          : minutes < range.low
          ? hx.warning
          : hx.onSurface,
      value: minutes,
      low: range.low,
      high: range.high,
      usualText:
          'Your usual: ${formatSleepMinutes(range.low.round())} – '
          '${formatSleepMinutes(range.high.round())}',
    );
  }
}

/// The three strengths a statement can have, with this one's lit.
class _HowSure extends StatelessWidget {
  const _HowSure(this.certainty);

  final InsightCertainty certainty;

  static const _levels = [
    (InsightCertainty.measured, 'Measured', 'A number from your night'),
    (InsightCertainty.pattern, 'Pattern', 'Seen across many nights'),
    (InsightCertainty.possibility, 'Maybe', 'A hunch, not proof yet'),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (level, name, meaning) in _levels) ...[
            if (level != InsightCertainty.measured) const SizedBox(width: 6),
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: level == certainty
                      ? hx.success.withValues(alpha: 0.12)
                      : null,
                  borderRadius: HxRadius.mdAll,
                  border: Border.all(
                    color: level == certainty
                        ? hx.success
                        : hx.outlineVariant.withValues(alpha: 0.4),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: level == certainty
                            ? hx.success
                            : hx.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      meaning,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: hx.onSurfaceVariant,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
