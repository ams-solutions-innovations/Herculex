import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/glass_container.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_insight.dart';
import 'package:herculex/features/sleep/presentation/sheets/sleep_why_sheet.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_section_title.dart';

/// How many findings show before "Show all".
const sleepInsightsCollapsedCount = 3;

/// The findings about the night, most important first. Only the top three
/// show until the user asks for the rest.
class SleepInsightsSection extends StatefulWidget {
  const SleepInsightsSection({super.key, required this.insights});

  final List<SleepInsight> insights;

  @override
  State<SleepInsightsSection> createState() => _SleepInsightsSectionState();
}

class _SleepInsightsSectionState extends State<SleepInsightsSection> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final insights = widget.insights;
    if (insights.isEmpty) return const SizedBox.shrink();
    final hidden = insights.length - sleepInsightsCollapsedCount;
    final shown = _expanded || hidden <= 0
        ? insights
        : insights.take(sleepInsightsCollapsedCount).toList();

    return GlassContainer(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SleepSectionTitle('WHAT STOOD OUT'),
          const SizedBox(height: 12),
          for (var i = 0; i < shown.length; i++) ...[
            if (i > 0) const SizedBox(height: 16),
            _InsightTile(insight: shown[i]),
          ],
          if (hidden > 0)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => setState(() => _expanded = !_expanded),
                child: Text(
                  _expanded ? 'Show less' : 'Show all (${insights.length})',
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// One finding: what it is, what it says and the one thing to do about it.
/// The numbers and research behind it are a tap away.
class _InsightTile extends StatelessWidget {
  const _InsightTile({required this.insight});

  final SleepInsight insight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final hasMore = insight.evidence.isNotEmpty || insight.research != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          insight.title,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          insight.body,
          style: theme.textTheme.bodySmall?.copyWith(height: 1.4),
        ),
        if (insight.suggestion != null) ...[
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.lightbulb_outline_rounded,
                size: 14,
                color: hx.domainRecovery,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  insight.suggestion!,
                  style: theme.textTheme.bodySmall?.copyWith(height: 1.35),
                ),
              ),
            ],
          ),
        ],
        if (hasMore)
          TextButton(
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
            ),
            onPressed: () =>
                SleepWhySheet.show(context, SleepWhySheet.insight(insight)),
            child: const Text('Why?'),
          ),
      ],
    );
  }
}
