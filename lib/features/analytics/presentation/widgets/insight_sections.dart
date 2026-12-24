import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/design_system/components/glass_container.dart';
import 'package:herculex/design_system/motion/hx_grow_transition.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_trends.dart';
import 'package:herculex/features/analytics/domain/insights/confidence.dart';
import 'package:herculex/features/analytics/domain/insights/insight_note.dart';
import 'package:herculex/features/analytics/presentation/sheets/insight_explain_sheet.dart';
import 'package:herculex/features/analytics/presentation/widgets/brief_trend_rows.dart';
import 'package:herculex/features/analytics/presentation/widgets/insight_note_card.dart';

Widget _heading(BuildContext context, String text) => Text(
  text,
  style: Theme.of(
    context,
  ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
);

/// What the user's own data has shown, a card each. Nothing at all while
/// there is no pattern.
class InsightPatternSection extends StatelessWidget {
  const InsightPatternSection({super.key, required this.patterns});

  final List<InsightNote> patterns;

  @override
  Widget build(BuildContext context) {
    if (patterns.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(context, 'Patterns'),
        for (final note in patterns) ...[
          const SizedBox(height: HxSpace.x3),
          InsightNoteCard(note: note),
        ],
        const SizedBox(height: HxSpace.x5),
      ],
    );
  }
}

/// The last four weeks, a card per measure with how sure its direction is.
class InsightTrendSection extends StatelessWidget {
  const InsightTrendSection({
    super.key,
    required this.trends,
    required this.notes,
  });

  final List<TrendRead> trends;

  /// By [TrendSource.key]; empty while the notes are being read.
  final Map<String, InsightNote> notes;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(context, 'Trends'),
        Text(
          "Last 4 weeks. Green means it's moving toward your goal.",
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: context.hx.onSurfaceVariant),
        ),
        for (final trend in trends) ...[
          const SizedBox(height: HxSpace.x3),
          _TrendCard(trend: trend, note: notes[trend.source.key]),
        ],
      ],
    );
  }
}

class _TrendCard extends StatelessWidget {
  const _TrendCard({required this.trend, required this.note});

  final TrendRead trend;
  final InsightNote? note;

  @override
  Widget build(BuildContext context) {
    void open() => context.push(AppPaths.insightsTrends(trend.source.key));
    // Under two weeks there is nothing to explain.
    final asks = note?.confidence == Confidence.hidden ? null : note;

    Widget card(BuildContext context, GlobalKey origin) => GlassContainer(
      key: origin,
      padding: const EdgeInsets.symmetric(
        horizontal: HxSpace.x5,
        vertical: HxSpace.x2,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: open,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: HxSpace.x3),
              // A card has room for "Resting heart rate" on two lines.
              child: BriefTrendLine(trend: trend, labelLines: 2),
            ),
          ),
          if (asks != null)
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: HxSpace.x2,
              children: [
                if (asks.badge case final badge?) InsightBadge(badge),
                TextButton(
                  onPressed: () => showInsightExplain(
                    context,
                    asks,
                    onOpenChart: open,
                    origin: origin,
                  ),
                  child: const Text('What does this mean?'),
                ),
              ],
            ),
        ],
      ),
    );

    return HxGrowSource(builder: card);
  }
}
