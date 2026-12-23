import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/hx_doodle.dart';
import 'package:herculex/design_system/components/hx_sheet.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/analytics/domain/insights/confidence.dart';
import 'package:herculex/features/analytics/domain/insights/insight_note.dart';

/// "What does this mean?": the sentence, the numbers behind it, how sure it
/// is, and that a link is not a cause.
Future<void> showInsightExplain(
  BuildContext context,
  InsightNote note, {
  VoidCallback? onOpenChart,
}) => HxSheet.show<void>(
  context,
  builder: (_) => _Explain(note: note, onOpenChart: onOpenChart),
);

class _Explain extends StatelessWidget {
  const _Explain({required this.note, this.onOpenChart});

  final InsightNote note;
  final VoidCallback? onOpenChart;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: hx.onSurfaceVariant,
      height: 1.35,
    );
    final filled = note.confidence == Confidence.solid ? 3 : 2;

    return HxSheet(
      title: 'What does this mean?',
      scrollable: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(child: HxDoodle(HxDoodleId.whatDoesThisMean, size: 120)),
          const SizedBox(height: 12),
          Text(
            note.sentence,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 8),
          for (final row in note.rows)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(row.label, style: theme.textTheme.bodyMedium),
                  ),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Text(
                      row.value,
                      textAlign: TextAlign.end,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 16),
          Row(
            children: [
              for (var i = 0; i < 3; i++)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Container(
                    key: ValueKey(
                      i < filled ? 'sure-dot-filled' : 'sure-dot-empty',
                    ),
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i < filled ? hx.onSurface : null,
                      border: Border.all(color: hx.onSurface, width: 1.5),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(note.howSure, style: muted),
          if (note.caveat case final caveat?) ...[
            const SizedBox(height: 4),
            Text(caveat, style: muted),
          ],
          const SizedBox(height: 4),
          Text('A link in your own data, not proof of cause.', style: muted),
          if (onOpenChart case final open?) ...[
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () {
                Navigator.of(context).pop();
                open();
              },
              child: const Text('Open chart'),
            ),
          ],
        ],
      ),
    );
  }
}
