import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_inputs.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_models.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_trends.dart';
import 'package:intl/intl.dart';

/// Green toward the goal, red away from it, amber flat.
Color trendColor(HxColors hx, TrendStatus status) => switch (status) {
  TrendStatus.good => hx.success,
  TrendStatus.bad => hx.danger,
  TrendStatus.flat => hx.warning,
  TrendStatus.neutral => hx.secondary,
};

class TrendSparkline extends StatelessWidget {
  const TrendSparkline({super.key, required this.points, required this.color});

  final List<DayValue> points;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _SparkPainter(points, color), size: Size.infinite);
}

class _SparkPainter extends CustomPainter {
  _SparkPainter(this.points, this.color);

  final List<DayValue> points;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    final first = points.first.date;
    final span = math.max(1, first.calendarDaysUntil(points.last.date));
    final low = points.map((p) => p.value).reduce(math.min);
    final high = points.map((p) => p.value).reduce(math.max);
    final range = high - low == 0 ? 1.0 : high - low;
    final path = Path();
    for (var i = 0; i < points.length; i++) {
      final x = first.calendarDaysUntil(points[i].date) / span * size.width;
      final y =
          size.height - 2 - (points[i].value - low) / range * (size.height - 4);
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_SparkPainter old) =>
      old.points != points || old.color != color;
}

/// The measure over the range, the dashed line ahead and the dotted goal.
class TrendChart extends StatelessWidget {
  const TrendChart({super.key, required this.trend});

  final TrendRead trend;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final color = trendColor(hx, trend.status);
    final first = trend.points.first.date;
    double x(DateTime d) => first.calendarDaysUntil(d).toDouble();
    final forecast = trend.forecast;
    final goal = trend.source.goal;
    final maxX = x(forecast?.date ?? trend.points.last.date);
    final values = [
      for (final p in trend.points) p.value,
      ?forecast?.value,
      ?goal,
    ];
    final low = values.reduce(math.min);
    final high = values.reduce(math.max);
    final pad = math.max((high - low) * 0.12, high.abs() * 0.01);
    final label = theme.textTheme.labelSmall?.copyWith(color: hx.secondary);

    return SizedBox(
      height: 200,
      child: LineChart(
        LineChartData(
          minX: 0,
          maxX: math.max(maxX, 1),
          minY: low - pad,
          maxY: high + pad,
          gridData: const FlGridData(show: false),
          borderData: FlBorderData(show: false),
          lineTouchData: const LineTouchData(enabled: false),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(),
            leftTitles: const AxisTitles(),
            rightTitles: const AxisTitles(),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 22,
                interval: math.max(maxX, 1),
                getTitlesWidget: (value, meta) => SideTitleWidget(
                  axisSide: meta.axisSide,
                  fitInside: SideTitleFitInsideData.fromTitleMeta(meta),
                  child: Text(
                    DateFormat('d MMM').format(first.addDays(value.round())),
                    style: label,
                  ),
                ),
              ),
            ),
          ),
          extraLinesData: ExtraLinesData(
            horizontalLines: [
              if (goal != null)
                HorizontalLine(
                  y: goal,
                  color: hx.secondary,
                  strokeWidth: 1,
                  dashArray: [2, 4],
                ),
            ],
          ),
          lineBarsData: [
            LineChartBarData(
              spots: [for (final p in trend.points) FlSpot(x(p.date), p.value)],
              color: color,
              barWidth: 2.5,
              dotData: const FlDotData(show: false),
            ),
            if (forecast != null)
              LineChartBarData(
                spots: [
                  FlSpot(x(trend.points.last.date), trend.latest),
                  FlSpot(x(forecast.date), forecast.value),
                ],
                color: color.withValues(alpha: 0.6),
                barWidth: 2,
                dashArray: [6, 5],
                dotData: const FlDotData(show: false),
              ),
          ],
        ),
      ),
    );
  }
}
