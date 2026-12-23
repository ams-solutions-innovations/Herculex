import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_trends.dart';
import 'package:herculex/features/analytics/presentation/widgets/trend_chart.dart';

/// The last four weeks, one line per measure. Each opens its chart.
class BriefTrendRows extends StatelessWidget {
  const BriefTrendRows({super.key, required this.trends});

  final List<TrendRead> trends;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;

    return HxCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Trends',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            "Last 4 weeks. Green means it's moving toward your goal.",
            style: theme.textTheme.bodySmall?.copyWith(color: hx.secondary),
          ),
          const SizedBox(height: HxSpace.x2),
          for (final trend in trends) _Row(trend: trend),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.trend});

  final TrendRead trend;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () => context.push(AppPaths.insightsTrends(trend.source.key)),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: HxSpace.x3),
      child: BriefTrendLine(trend: trend),
    ),
  );
}

/// One measure on one line: what it is, its shape and where it is heading.
class BriefTrendLine extends StatelessWidget {
  const BriefTrendLine({super.key, required this.trend, this.labelLines = 1});

  final TrendRead trend;

  /// Lines the measure's name may take before it is cut off.
  final int labelLines;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final color = trendColor(hx, trend.status);

    return Row(
      children: [
        Expanded(
          flex: 4,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                trend.source.label,
                maxLines: labelLines,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall,
              ),
              Text(
                trend.source.format(trend.latest),
                style: theme.textTheme.bodySmall?.copyWith(color: hx.secondary),
              ),
            ],
          ),
        ),
        Expanded(
          flex: 3,
          child: SizedBox(
            height: 28,
            child: TrendSparkline(points: trend.points, color: color),
          ),
        ),
        const SizedBox(width: HxSpace.x3),
        Expanded(
          flex: 3,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                trend.word,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                trend.source.formatChange(trend.change),
                style: theme.textTheme.bodySmall?.copyWith(color: hx.secondary),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
