// lib/features/sleep/presentation/widgets/sleep_lifting_correlation_chart.dart
import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/glass_container.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/analytics/domain/insights/confidence.dart';
import 'package:herculex/features/analytics/presentation/widgets/insight_floor.dart';
import 'package:herculex/features/sleep/domain/sleep_lifting_correlation.dart';

/// Scatter chart showing empirical correlation between sleep duration and perceived exertion (RPE).
class SleepLiftingCorrelationChart extends StatelessWidget {
  final SleepLiftingCorrelation correlation;

  const SleepLiftingCorrelationChart({super.key, required this.correlation});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final points = correlation.sleepVsRpePoints;
    final level = insightLevel(context, correlation.days);

    return GlassContainer(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // The titles wrap before they push the badge off the card.
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'SLEEP VS. WORKOUT RPE',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppColors.secondary,
                        letterSpacing: 1.2,
                        fontWeight: FontWeight.bold,
                        fontSize: 11,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Sleep hours (X) vs. Session RPE (Y)',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: context.hxSwap(
                          AppColors.tertiary,
                          (hx) => hx.onSurfaceVariant,
                        ),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (level != Confidence.hidden)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: context.hxSwap(
                      const Color(0xFF6366F1).withValues(alpha: 0.15),
                      (hx) => hx.domainRecovery.withValues(alpha: 0.15),
                    ),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: context.hxSwap(
                        const Color(0xFF6366F1).withValues(alpha: 0.35),
                        (hx) => hx.domainRecovery.withValues(alpha: 0.35),
                      ),
                    ),
                  ),
                  child: Text(
                    'R² FIT: ${correlation.r2Rpe.toStringAsFixed(2)}',
                    style: TextStyle(
                      color: context.hxSwap(
                        const Color(0xFF818CF8),
                        (hx) => hx.domainRecovery,
                      ),
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 20),

          // Scatter Chart or Empty state
          SizedBox(
            height: 180,
            child: points.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        'No correlation data available yet.\nLog workouts and sleep to observe empirical stress curves.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.secondary,
                          height: 1.4,
                        ),
                      ),
                    ),
                  )
                : _buildScatter(context, points),
          ),
          const SizedBox(height: 16),

          // Empirical insight message
          InsightFloor(
            days: correlation.days,
            since: 'with sleep and RPE',
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: context.hxSwap(
                    const Color(0xFF6366F1).withValues(alpha: 0.2),
                    (hx) => hx.domainRecovery.withValues(alpha: 0.2),
                  ),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.auto_awesome_rounded,
                    size: 16,
                    color: context.hxSwap(
                      const Color(0xFF818CF8),
                      (hx) => hx.domainRecovery,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      correlation.rpeInsight,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurface,
                        fontSize: 11,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScatter(BuildContext context, List<CorrelationPoint> points) {
    final minXVal = points.map((p) => p.x).reduce(math.min);
    final maxXVal = points.map((p) => p.x).reduce(math.max);
    final minYVal = points.map((p) => p.y).reduce(math.min);
    final maxYVal = points.map((p) => p.y).reduce(math.max);

    final minX = math.max(0.0, (minXVal - 0.5).floorToDouble());
    final maxX = (maxXVal + 0.5).ceilToDouble();
    final safeMaxX = (maxX - minX < 2.0) ? minX + 2.0 : maxX;

    final minY = math.max(1.0, (minYVal - 0.5).floorToDouble());
    final maxY = math.min(10.0, (maxYVal + 0.5).ceilToDouble());
    final safeMaxY = (maxY - minY < 2.0) ? math.min(10.0, minY + 2.0) : maxY;

    return ScatterChart(
      ScatterChartData(
        minX: minX,
        maxX: safeMaxX,
        minY: minY,
        maxY: safeMaxY,
        scatterSpots: points
            .map(
              (p) => ScatterSpot(
                p.x,
                p.y,
                dotPainter: FlDotCirclePainter(
                  radius: 5.5,
                  color: context.hxSwap(
                    const Color(0xFF6366F1),
                    (hx) => hx.domainRecovery,
                  ),
                  strokeWidth: 2,
                  strokeColor: context.hxSwap(
                    Colors.white,
                    (hx) => hx.surfaceContainer,
                  ),
                ),
              ),
            )
            .toList(),
        gridData: FlGridData(
          show: true,
          horizontalInterval: 2.0,
          verticalInterval: 2.0,
          getDrawingHorizontalLine: (_) => FlLine(
            color: context.hxSwap(
              Colors.white.withValues(alpha: 0.05),
              (hx) => hx.outlineVariant,
            ),
            strokeWidth: 1,
            dashArray: [4, 4],
          ),
          getDrawingVerticalLine: (_) => FlLine(
            color: context.hxSwap(
              Colors.white.withValues(alpha: 0.05),
              (hx) => hx.outlineVariant,
            ),
            strokeWidth: 1,
            dashArray: [4, 4],
          ),
        ),
        borderData: FlBorderData(show: false),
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
              interval: 2.0,
              getTitlesWidget: (val, _) {
                return Text(
                  'RPE ${val.toInt()}',
                  style: TextStyle(color: AppColors.secondary, fontSize: 9),
                );
              },
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 20,
              interval: 2.0,
              getTitlesWidget: (val, _) {
                return Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '${val.toInt()}h',
                    style: TextStyle(color: AppColors.secondary, fontSize: 10),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
