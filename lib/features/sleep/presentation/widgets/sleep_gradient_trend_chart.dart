import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/glass_container.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/sleep/domain/intelligence/iso_day.dart';
import 'package:herculex/features/sleep/domain/sleep_duration_format.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';
import 'package:herculex/features/sleep/domain/sleep_trend.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_section_title.dart';
import 'package:intl/intl.dart';

/// Sleep over 30 days, 90 days, a year or everything, against the goal. Points
/// without data are gaps, never joined or drawn as zero.
class SleepGradientTrendChart extends StatefulWidget {
  const SleepGradientTrendChart({
    super.key,
    required this.history,
    this.targetHours = 8.0,
    this.todayIso,
  });

  final List<SleepRecord> history;
  final double targetHours;

  /// The last day of the chart; the newest night when null.
  final String? todayIso;

  @override
  State<SleepGradientTrendChart> createState() =>
      _SleepGradientTrendChartState();
}

class _SleepGradientTrendChartState extends State<SleepGradientTrendChart> {
  var _range = SleepTrendRange.month;

  static String _comparedWith(SleepTrendRange range) => switch (range) {
    SleepTrendRange.month => 'the 30 days before',
    SleepTrendRange.quarter => 'the 90 days before',
    SleepTrendRange.year => 'the year before',
    SleepTrendRange.all => '',
  };

  static String _pointsAre(SleepTrendRange range) => switch (range) {
    SleepTrendRange.month => 'Each point is a night.',
    SleepTrendRange.quarter => 'Each point is a week.',
    SleepTrendRange.year || SleepTrendRange.all => 'Each point is a month.',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: hx.onSurfaceVariant,
      fontSize: 11,
    );
    final today =
        widget.todayIso ??
        widget.history.fold<String>(
          '',
          (latest, r) => r.dateIso.compareTo(latest) > 0 ? r.dateIso : latest,
        );
    final trend = today.isEmpty
        ? null
        : sleepTrend(
            {for (final r in widget.history) r.dateIso: r.totalHours},
            range: _range,
            todayIso: today,
          );
    final average = trend?.averageHours;
    final change = trend?.changeMinutes;

    return GlassContainer(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SleepSectionTitle('LONG-TERM TREND'),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            children: [
              for (final range in SleepTrendRange.values)
                ChoiceChip(
                  label: Text(range.label),
                  selected: _range == range,
                  showCheckmark: false,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => setState(() => _range = range),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (average != null)
            Text(
              '${formatSleepDuration(average)} a night on average',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          if (change != null)
            Text(
              '${change > 0 ? '+' : '−'}${change.abs()} min vs '
              '${_comparedWith(_range)}',
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          Text('Goal ${formatSleepDuration(widget.targetHours)}', style: muted),
          const SizedBox(height: 16),
          SizedBox(
            height: 240,
            child: average == null
                ? Center(child: Text('No nights recorded yet.', style: muted))
                : LineChart(_data(context, trend!)),
          ),
          if (average != null) ...[
            const SizedBox(height: 6),
            Text(
              '${_pointsAre(_range)} A break in the line is time without '
              'data.',
              style: muted,
            ),
          ],
        ],
      ),
    );
  }

  LineChartData _data(BuildContext context, SleepTrend trend) {
    final hx = context.hx;
    final label = TextStyle(color: hx.onSurfaceVariant, fontSize: 9);
    final buckets = trend.buckets;
    final spots = [
      for (var i = 0; i < buckets.length; i++)
        buckets[i].averageHours == null
            ? FlSpot.nullSpot
            : FlSpot(i.toDouble(), buckets[i].averageHours!),
    ];
    final top = buckets
        .map((b) => b.averageHours ?? 0)
        .fold(widget.targetHours, math.max);
    final format = DateFormat(
      trend.range == SleepTrendRange.month ||
              trend.range == SleepTrendRange.quarter
          ? 'd MMM'
          : 'MMM yy',
    );
    final last = buckets.length - 1;

    return LineChartData(
      minX: 0,
      maxX: math.max(1.0, last.toDouble()),
      minY: 0,
      maxY: math.max(10.0, (top + 1).ceilToDouble()),
      gridData: FlGridData(
        horizontalInterval: 2,
        drawVerticalLine: false,
        getDrawingHorizontalLine: (_) => FlLine(
          color: hx.outlineVariant.withValues(alpha: 0.25),
          strokeWidth: 1,
        ),
      ),
      // Its own line: a goal of 7h 15m falls between the 2 h grid lines.
      extraLinesData: ExtraLinesData(
        horizontalLines: [
          HorizontalLine(
            y: widget.targetHours,
            color: hx.success.withValues(alpha: 0.7),
            strokeWidth: 1.5,
            dashArray: [6, 4],
          ),
        ],
      ),
      lineTouchData: LineTouchData(
        touchTooltipData: LineTouchTooltipData(
          getTooltipColor: (_) => hx.surfaceContainer,
          getTooltipItems: (touched) => [
            for (final spot in touched)
              LineTooltipItem(
                '${formatSleepDuration(spot.y)}\n'
                '${format.format(parseIsoDay(buckets[spot.spotIndex].fromIso))}',
                TextStyle(
                  color: hx.onSurface,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
          ],
        ),
      ),
      titlesData: FlTitlesData(
        topTitles: const AxisTitles(),
        rightTitles: const AxisTitles(),
        leftTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 28,
            interval: 2,
            getTitlesWidget: (value, _) => value == 0
                ? const SizedBox.shrink()
                : Text('${value.toInt()}h', style: label),
          ),
        ),
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 22,
            interval: 1,
            getTitlesWidget: (value, meta) {
              final i = value.round();
              if (i > last || (i != 0 && i != last && i != last ~/ 2)) {
                return const SizedBox.shrink();
              }
              return SideTitleWidget(
                axisSide: meta.axisSide,
                fitInside: SideTitleFitInsideData.fromTitleMeta(meta),
                child: Text(
                  format.format(parseIsoDay(buckets[i].fromIso)),
                  style: label,
                ),
              );
            },
          ),
        ),
      ),
      borderData: FlBorderData(show: false),
      lineBarsData: [
        LineChartBarData(
          spots: spots,
          color: hx.domainRecovery,
          barWidth: 2.5,
          isStrokeCapRound: true,
          // Dots keep a single night between two gaps visible.
          dotData: FlDotData(
            getDotPainter: (_, _, _, _) => FlDotCirclePainter(
              radius: buckets.length > 20 ? 2 : 3.5,
              color: hx.domainRecovery,
              strokeWidth: 0,
            ),
          ),
          belowBarData: BarAreaData(
            show: true,
            color: hx.domainRecovery.withValues(alpha: 0.12),
          ),
        ),
      ],
    );
  }
}
