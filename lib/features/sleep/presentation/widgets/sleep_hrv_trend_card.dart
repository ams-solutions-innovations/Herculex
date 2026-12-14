import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/glass_container.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/sleep/domain/intelligence/hrv_trend.dart';
import 'package:herculex/features/sleep/domain/intelligence/iso_day.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_section_title.dart';
import 'package:intl/intl.dart';

/// The 30-night run of the 7-night HRV average, drawn over the usual range
/// the user's own history sets.
class SleepHrvTrendCard extends StatelessWidget {
  const SleepHrvTrendCard({super.key, required this.trend});

  final HrvTrend trend;

  static String statusText(HrvTrend t) => switch (t.status) {
    HrvTrendStatus.insufficient =>
      'Needs overnight HRV on 5 of the last 7 nights.',
    HrvTrendStatus.withinRange =>
      'Your weekly average is within your usual range.',
    HrvTrendStatus.aboveRange =>
      'Your weekly average is above your usual range.',
    HrvTrendStatus.belowRange =>
      'Your weekly average is below your usual range.',
    HrvTrendStatus.belowRangeNarrowing =>
      'Below your usual range, and unusually steady.',
    HrvTrendStatus.belowRangeUnstable =>
      'Below your usual range, and swinging more than usual.',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final spots = [
      for (var i = 0; i < trend.series.length; i++)
        if (trend.series[i].rollingMs != null)
          FlSpot(i.toDouble(), trend.series[i].rollingMs!),
    ];
    final low = trend.bandLowMs;
    final high = trend.bandHighMs;

    return GlassContainer(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SleepSectionTitle('HRV TREND'),
          const SizedBox(height: 4),
          Text(
            statusText(trend),
            style: theme.textTheme.bodySmall?.copyWith(height: 1.35),
          ),
          if (trend.rollingMs != null && low != null && high != null)
            Text(
              'Weekly average ${trend.rollingMs!.round()} ms · your usual '
              '${low.round()}–${high.round()} ms',
              style: theme.textTheme.bodySmall?.copyWith(
                color: hx.onSurfaceVariant,
                fontSize: 11,
              ),
            ),
          if (spots.length >= 2) ...[
            const SizedBox(height: 12),
            SizedBox(
              height: 130,
              child: LineChart(_data(context, spots, low, high)),
            ),
          ],
        ],
      ),
    );
  }

  LineChartData _data(
    BuildContext context,
    List<FlSpot> spots,
    double? low,
    double? high,
  ) {
    final hx = context.hx;
    final ys = [for (final s in spots) s.y, ?low, ?high];
    final min = ys.reduce((a, b) => a < b ? a : b);
    final max = ys.reduce((a, b) => a > b ? a : b);
    final pad = ((max - min) * 0.15).clamp(1.0, double.infinity);
    return LineChartData(
      minX: 0,
      maxX: (trend.series.length - 1).toDouble(),
      minY: min - pad,
      maxY: max + pad,
      gridData: const FlGridData(show: false),
      borderData: FlBorderData(show: false),
      titlesData: FlTitlesData(
        topTitles: const AxisTitles(),
        rightTitles: const AxisTitles(),
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 22,
            // The first night, the middle one and the last: enough to read
            // the dates without crowding them.
            interval: 1,
            getTitlesWidget: (value, meta) {
              final last = trend.series.length - 1;
              final i = value.round();
              if (i != 0 && i != last && i != last ~/ 2) {
                return const SizedBox.shrink();
              }
              return SideTitleWidget(
                axisSide: meta.axisSide,
                fitInside: SideTitleFitInsideData.fromTitleMeta(meta),
                child: Text(
                  DateFormat(
                    'd MMM',
                  ).format(parseIsoDay(trend.series[i].dateIso)),
                  style: TextStyle(color: hx.onSurfaceVariant, fontSize: 9),
                ),
              );
            },
          ),
        ),
        leftTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 32,
            getTitlesWidget: (value, meta) =>
                value == meta.min || value == meta.max
                ? const SizedBox.shrink()
                : Text(
                    value.round().toString(),
                    style: TextStyle(color: hx.onSurfaceVariant, fontSize: 9),
                  ),
          ),
        ),
      ),
      lineTouchData: const LineTouchData(enabled: false),
      rangeAnnotations: RangeAnnotations(
        horizontalRangeAnnotations: [
          if (low != null && high != null)
            HorizontalRangeAnnotation(
              y1: low,
              y2: high,
              color: hx.domainRecovery.withValues(alpha: 0.15),
            ),
        ],
      ),
      lineBarsData: [
        LineChartBarData(
          spots: spots,
          isCurved: true,
          preventCurveOverShooting: true,
          color: hx.domainRecovery,
          barWidth: 2.5,
          dotData: const FlDotData(show: false),
        ),
      ],
    );
  }
}
