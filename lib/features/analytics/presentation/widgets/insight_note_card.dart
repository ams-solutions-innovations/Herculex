import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/glass_container.dart';
import 'package:herculex/design_system/components/hx_tint.dart';
import 'package:herculex/design_system/motion/hx_grow_transition.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/analytics/domain/insights/insight_note.dart';
import 'package:herculex/features/analytics/presentation/sheets/insight_explain_sheet.dart';

/// The tile an area's notes wear.
HxBlock insightBlock(InsightArea area) => switch (area) {
  InsightArea.sleep => HxBlock.sleep,
  InsightArea.training => HxBlock.training,
  InsightArea.food => HxBlock.food,
  InsightArea.body => HxBlock.body,
};

/// The "Early pattern" pill, inked to read on [on].
class InsightBadge extends StatelessWidget {
  const InsightBadge(this.text, {super.key, this.on});

  final String text;
  final Color? on;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: hx.warning.withValues(alpha: 0.15),
        borderRadius: HxRadius.pillAll,
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: context.hxInk(hx.warning, tint: 0.15, on: on),
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}

/// One pattern from the user's own data: the sentence, the two numbers it
/// compares and a way to ask what it means.
class InsightNoteCard extends StatelessWidget {
  const InsightNoteCard({super.key, required this.note});

  final InsightNote note;

  @override
  Widget build(BuildContext context) => HxTint(
    block: insightBlock(note.area),
    // Built under the tint, so it reads the tile it sits on.
    child: HxGrowSource(
      builder: (context, origin) =>
          KeyedSubtree(key: origin, child: _card(context, origin)),
    ),
  );

  Widget _card(BuildContext context, GlobalKey origin) {
    final theme = Theme.of(context);
    final hx = context.hx;
    var top = 0.0;
    for (final bar in note.bars) {
      if (bar.value > top) top = bar.value;
    }
    return GlassContainer(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (note.badge case final badge?) ...[
            InsightBadge(badge, on: HxTint.fillOf(context)),
            const SizedBox(height: 8),
          ],
          Text(
            note.title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            note.sentence,
            style: theme.textTheme.bodyMedium?.copyWith(height: 1.35),
          ),
          for (var i = 0; i < note.bars.length; i++) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    note.bars[i].label,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  note.bars[i].text,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: HxRadius.pillAll,
              child: ColoredBox(
                color: context.hxTrack ?? hx.outlineVariant,
                child: FractionallySizedBox(
                  widthFactor: top == 0
                      ? 0.02
                      : (note.bars[i].value / top).clamp(0.02, 1.0),
                  alignment: Alignment.centerLeft,
                  child: ColoredBox(
                    // The first bar is the one the sentence is about.
                    color: i == 0 ? hx.onSurface : hx.onSurfaceVariant,
                    child: const SizedBox(height: 8, width: double.infinity),
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 6),
          TextButton(
            onPressed: () => showInsightExplain(context, note, origin: origin),
            child: const Text('What does this mean?'),
          ),
        ],
      ),
    );
  }
}
