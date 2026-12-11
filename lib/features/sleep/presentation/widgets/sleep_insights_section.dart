import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/glass_container.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_insight.dart';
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

class _InsightTile extends StatelessWidget {
  const _InsightTile({required this.insight});

  final SleepInsight insight;

  static const _certaintyCaption = {
    InsightCertainty.measured: null,
    InsightCertainty.pattern: 'A pattern in your own nights',
    InsightCertainty.possibility: 'A possibility, not a finding',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: hx.onSurfaceVariant,
      fontSize: 11,
      height: 1.35,
    );
    final caption = _certaintyCaption[insight.certainty];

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
        for (final line in insight.evidence) ...[
          const SizedBox(height: 2),
          Text(line, style: muted),
        ],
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
        if (insight.research != null) ...[
          const SizedBox(height: 6),
          Text(insight.research!.text, style: muted),
          Text('Source: ${insight.research!.source}', style: muted),
        ],
        if (caption != null) ...[
          const SizedBox(height: 4),
          Text(caption, style: muted?.copyWith(fontStyle: FontStyle.italic)),
        ],
      ],
    );
  }
}
