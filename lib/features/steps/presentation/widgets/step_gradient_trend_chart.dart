import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/glass_container.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/steps/domain/step_record.dart';
import 'package:intl/intl.dart';

/// Animated gradient spline chart displaying multi-day step volume trends and target line.
class StepGradientTrendChart extends StatefulWidget {
  final List<StepRecord> history;
  final int targetSteps;

  const StepGradientTrendChart({
    super.key,
    required this.history,
    this.targetSteps = 10000,
  });

  @override
  State<StepGradientTrendChart> createState() => _StepGradientTrendChartState();
}

class _StepGradientTrendChartState extends State<StepGradientTrendChart> {
  int _selectedDays = 7;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final displayedRecords = widget.history
        .take(_selectedDays)
        .toList()
        .reversed
        .toList();

    return GlassContainer(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'STEP VOLUME TREND',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: AppColors.secondary,
                      letterSpacing: 1.2,
                      fontWeight: FontWeight.bold,
                      fontSize: 11,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Trailing $_selectedDays days (target: ${(widget.targetSteps / 1000).toStringAsFixed(0)}k)',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.tertiary,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  _buildTimeframePill('7D', 7),
                  const SizedBox(width: 6),
                  _buildTimeframePill('30D', 30),
                ],
              ),
            ],
          ),
          const SizedBox(height: 24),
          SizedBox(
            height: 190,
            child: displayedRecords.isEmpty
                ? Center(
                    child: Text(
                      'No step history records available yet.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.secondary,
                      ),
                    ),
                  )
                : _buildLineChart(displayedRecords, theme),
          ),
        ],
      ),
    );
  }

  Widget _buildTimeframePill(String label, int days) {
    final isSelected = _selectedDays == days;
    return InkWell(
      onTap: () => setState(() => _selectedDays = days),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: isSelected
              ? context.hxSwap(const Color(0xFFF59E0B), (hx) => hx.warning)
              : AppColors.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected
                ? context.hxSwap(const Color(0xFFF59E0B), (hx) => hx.warning)
                : AppColors.outlineVariant.withValues(alpha: 0.2),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: isSelected
                ? context.hxSwap(Colors.black, (hx) => hx.onPrimary)
                : AppColors.secondary,
          ),
        ),
      ),
    );
  }

  Widget _buildLineChart(List<StepRecord> records, ThemeData theme) {
    final spots = <FlSpot>[];
    for (var i = 0; i < records.length; i++) {
      // Y value in thousands of steps
      spots.add(FlSpot(i.toDouble(), records[i].stepCount / 1000.0));
    }

    final targetInK = widget.targetSteps / 1000.0;
    final maxStepsInK = records
        .map((r) => r.stepCount / 1000.0)
        .fold(targetInK, math.max);
    final maxY = math.max(12.0, (maxStepsInK * 1.2).ceilToDouble());

    return LineChart(
      LineChartData(
        minX: 0,
        maxX: math.max(1.0, (records.length - 1).toDouble()),
        minY: 0,
        maxY: maxY,
        // fixed-colour-start: chart tooltip, own background and text
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => const Color(0xFF1E293B),
            getTooltipItems: (touchedSpots) {
              return touchedSpots.map((spot) {
                final idx = spot.spotIndex;
                final r = (idx >= 0 && idx < records.length)
                    ? records[idx]
                    : null;
                final steps = (spot.y * 1000).round();
                final dateStr = r?.dateIso ?? '';
                return LineTooltipItem(
                  '$steps steps\n',
                  const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                  children: [
                    TextSpan(
                      text: dateStr,
                      style: const TextStyle(
                        color: Color(0xFFF59E0B),
                        fontSize: 10,
                        fontWeight: FontWeight.normal,
                      ),
                    ),
                  ],
                );
              }).toList();
            },
          ),
        ),
        // fixed-colour-end
        gridData: FlGridData(
          show: true,
          horizontalInterval: 5.0,
          drawVerticalLine: false,
          getDrawingHorizontalLine: (val) {
            if ((val - targetInK).abs() < 0.2) {
              return FlLine(
                color: context
                    .hxSwap(const Color(0xFF10B981), (hx) => hx.success)
                    .withValues(alpha: 0.6),
                strokeWidth: 1.5,
                dashArray: [6, 4],
              );
            }
            return FlLine(
              color: context.hxSwap(
                Colors.white.withValues(alpha: 0.05),
                (hx) => hx.outlineVariant,
              ),
              strokeWidth: 1,
            );
          },
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              interval: 5.0,
              getTitlesWidget: (val, _) {
                if (val == 0) return const SizedBox.shrink();
                return Text(
                  '${val.toInt()}k',
                  style: TextStyle(color: AppColors.secondary, fontSize: 10),
                );
              },
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 22,
              interval: _selectedDays == 7 ? 1.0 : 5.0,
              getTitlesWidget: (val, _) {
                final idx = val.toInt();
                if (idx < 0 || idx >= records.length) {
                  return const SizedBox.shrink();
                }
                final dateStr = records[idx].dateIso;
                try {
                  final dt = DateTime.parse(dateStr);
                  final label = DateFormat(
                    _selectedDays == 7 ? 'E' : 'd/M',
                  ).format(dt);
                  return Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      label,
                      style: TextStyle(color: AppColors.secondary, fontSize: 9),
                    ),
                  );
                } catch (_) {
                  return const SizedBox.shrink();
                }
              },
            ),
          ),
        ),
        borderData: FlBorderData(show: false),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: true,
            curveSmoothness: 0.35,
            preventCurveOverShooting: true,
            gradient: LinearGradient(
              colors: [
                context.hxSwap(const Color(0xFFF59E0B), (hx) => hx.warning),
                context.hxInk(const Color(0xFF06B6D4)),
              ],
            ),
            barWidth: 3.5,
            isStrokeCapRound: true,
            dotData: FlDotData(
              show: _selectedDays == 7,
              getDotPainter: (spot, percent, barData, index) {
                return FlDotCirclePainter(
                  radius: 3.5,
                  color: context.hxInk(const Color(0xFF06B6D4)),
                  strokeWidth: 2,
                  strokeColor: context.hxSwap(
                    const Color(0xFF0F172A),
                    (hx) => hx.surfaceContainer,
                  ),
                );
              },
            ),
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  context
                      .hxSwap(const Color(0xFFF59E0B), (hx) => hx.warning)
                      .withValues(alpha: 0.25),
                  context.hxInk(const Color(0xFF06B6D4)).withValues(alpha: 0.0),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
