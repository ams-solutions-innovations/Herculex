import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:intl/intl.dart';

class MeasurementTrendChart extends StatelessWidget {
  const MeasurementTrendChart({
    super.key,
    required this.rows,
    required this.unit,
    this.targetValue,
  });

  final List<BodyMeasurementData> rows;
  final String unit;
  final double? targetValue;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => _plot(context, constraints.maxWidth),
  );

  Widget _plot(BuildContext context, double width) {
    if (rows.isEmpty) return const SizedBox.shrink();
    final hx = context.hx;
    final targetValue = this.targetValue;

    final spots = <FlSpot>[];
    for (var i = 0; i < rows.length; i++) {
      spots.add(FlSpot(i.toDouble(), rows[i].value));
    }

    var minY = rows.map((e) => e.value).reduce((a, b) => a < b ? a : b);
    var maxY = rows.map((e) => e.value).reduce((a, b) => a > b ? a : b);

    final hasTarget =
        targetValue != null &&
        targetValue > 0 &&
        !targetValue.isNaN &&
        !targetValue.isInfinite;

    if (hasTarget) {
      if (targetValue < minY) minY = targetValue;
      if (targetValue > maxY) maxY = targetValue;
    }

    final padding = (maxY - minY) * 0.15;
    final effectivePadding = padding == 0 ? 1.0 : padding;
    final chartMinY = (minY - effectivePadding).floorToDouble();
    final chartMaxY = (maxY + effectivePadding).ceilToDouble();

    final textScaler = MediaQuery.textScalerOf(context);
    final yLabelsWidth = math.max(38.0, textScaler.scale(27));
    final plotWidth = math.max(0.0, width - yLabelsWidth);
    final labelGap = textScaler.scale(58);
    final labelCount = (plotWidth / labelGap).floor().clamp(2, 5);
    final lastIndex = rows.length - 1;
    final interval = math.max(1, (lastIndex / (labelCount - 1)).ceil());
    final dateStyle = DefaultTextStyle.of(
      context,
    ).style.copyWith(color: hx.onSurfaceVariant, fontSize: 10);
    final dates = _dateLabels(context, plotWidth, interval, dateStyle);

    return SizedBox(
      height: 180 + textScaler.scale(20),
      child: LineChart(
        LineChartData(
          minX: 0,
          // With one measurement the inferred x-range collapses to a point and
          // fl_chart's `(x - minX) / (maxX - minX)` goes NaN — a RenderBox
          // assertion on the user's very first body measurement.
          maxX: spots.length > 1 ? (spots.length - 1).toDouble() : 1.0,
          minY: chartMinY,
          maxY: chartMaxY,
          extraLinesData: !hasTarget
              ? null
              : ExtraLinesData(
                  horizontalLines: [
                    HorizontalLine(
                      y: targetValue,
                      color: hx.primary.withValues(alpha: 0.6),
                      strokeWidth: 1.5,
                      dashArray: [6, 4],
                      label: HorizontalLineLabel(
                        show: true,
                        alignment: Alignment.topRight,
                        padding: const EdgeInsets.only(right: 8, bottom: 2),
                        style: TextStyle(
                          color: hx.primary,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                        labelResolver: (_) =>
                            'Target: ${targetValue.toStringAsFixed(1)} $unit',
                      ),
                    ),
                  ],
                ),
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            horizontalInterval: (chartMaxY - chartMinY) / 4 > 0
                ? (chartMaxY - chartMinY) / 4
                : 1,
            getDrawingHorizontalLine: (value) => FlLine(
              color: hx.outlineVariant.withValues(alpha: 0.2),
              strokeWidth: 1,
            ),
          ),
          titlesData: FlTitlesData(
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: yLabelsWidth,
                getTitlesWidget: (val, meta) {
                  return Text(
                    val.toStringAsFixed(0),
                    style: TextStyle(color: hx.onSurfaceVariant, fontSize: 10),
                  );
                },
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 8 + textScaler.scale(16),
                interval: interval.toDouble(),
                getTitlesWidget: (val, meta) {
                  final date = dates[val.round()];
                  if (date == null) return const SizedBox.shrink();
                  return SideTitleWidget(
                    axisSide: meta.axisSide,
                    space: 6,
                    fitInside: SideTitleFitInsideData.fromTitleMeta(
                      meta,
                      distanceFromEdge: 0,
                    ),
                    child: Text(date, style: dateStyle),
                  );
                },
              ),
            ),
            rightTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            topTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
          ),
          borderData: FlBorderData(show: false),
          lineTouchData: LineTouchData(
            touchTooltipData: LineTouchTooltipData(
              getTooltipItems: (touchedSpots) {
                return touchedSpots.map((spot) {
                  final idx = spot.spotIndex;
                  final dateStr = idx < rows.length ? rows[idx].dateIso : '';
                  final date = DateTime.tryParse(dateStr);
                  final formattedDate = date != null
                      ? DateFormat('d MMM yyyy').format(date)
                      : dateStr;
                  return LineTooltipItem(
                    '${spot.y.toStringAsFixed(1)} $unit\n',
                    const TextStyle(
                      // fixed-colour: chart tooltip on its own dark bubble
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                    children: [
                      TextSpan(
                        text: formattedDate,
                        style: const TextStyle(
                          // fixed-colour: chart tooltip on its own dark bubble
                          color: Colors.white70,
                          fontWeight: FontWeight.normal,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  );
                }).toList();
              },
            ),
          ),
          lineBarsData: [
            LineChartBarData(
              spots: spots,
              isCurved: rows.length > 1,
              color: hx.primary,
              barWidth: 3.5,
              isStrokeCapRound: true,
              dotData: FlDotData(
                show: rows.length < 15,
                getDotPainter: (spot, percent, barData, index) =>
                    FlDotCirclePainter(
                      radius: 4,
                      color: hx.primary,
                      strokeWidth: 2,
                      strokeColor: Theme.of(context).scaffoldBackgroundColor,
                    ),
              ),
              belowBarData: BarAreaData(
                show: true,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    hx.primary.withValues(alpha: 0.3),
                    hx.primary.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The last reading is always labelled. Only add the other ticks if the
  /// measured strings fit after the chart nudges edge labels inwards.
  Map<int, String> _dateLabels(
    BuildContext context,
    double width,
    int interval,
    TextStyle style,
  ) {
    final format = DateFormat('d MMM');
    final direction = Directionality.of(context);
    final textScaler = MediaQuery.textScalerOf(context);
    final last = rows.length - 1;
    const gap = 6.0;

    String? dateAt(int i) {
      final date = DateTime.tryParse(rows[i].dateIso);
      return date == null ? null : format.format(date);
    }

    double labelWidth(String text) => TextPainter.computeWidth(
      text: TextSpan(text: text, style: style),
      textDirection: direction,
      textScaler: textScaler,
    );

    final end = dateAt(last);
    final endLeft = end == null ? width : width - labelWidth(end) - gap;
    final labels = <int, String>{};
    var previousRight = -gap;
    for (var i = 0; i < last; i += interval) {
      final date = dateAt(i);
      if (date == null || date == end || labels.containsValue(date)) continue;
      final size = labelWidth(date);
      final x = i * width / last;
      final left = (x - size / 2).clamp(0.0, math.max(0.0, width - size));
      if (left < previousRight + gap || left + size > endLeft) continue;
      labels[i] = date;
      previousRight = left + size;
    }
    if (end != null) labels[last] = end;
    return labels;
  }
}
