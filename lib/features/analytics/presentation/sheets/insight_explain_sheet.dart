import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/hx_doodle.dart';
import 'package:herculex/design_system/components/hx_screen_shell.dart';
import 'package:herculex/design_system/components/hx_sheet.dart';
import 'package:herculex/design_system/motion/hx_grow_transition.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/analytics/domain/insights/confidence.dart';
import 'package:herculex/features/analytics/domain/insights/insight_note.dart';

/// "What does this mean?": the sentence, the numbers behind it, how sure it
/// is, and that a link is not a cause. A design that moves grows it out of the
/// card at [origin]; otherwise it is a sheet.
Future<void> showInsightExplain(
  BuildContext context,
  InsightNote note, {
  VoidCallback? onOpenChart,
  GlobalKey? origin,
}) {
  if (origin != null && context.hxLook.livingMotion) {
    return showHxGrowingCard<void>(
      context,
      origin: origin,
      builder: (_) => HxScreenShell(
        title: _title,
        children: [_Explain(note: note, onOpenChart: onOpenChart, grow: true)],
      ),
    );
  }
  return HxSheet.show<void>(
    context,
    builder: (_) => HxSheet(
      title: _title,
      scrollable: false,
      child: _Explain(note: note, onOpenChart: onOpenChart),
    ),
  );
}

const _title = 'What does this mean?';

class _Explain extends StatelessWidget {
  const _Explain({required this.note, this.onOpenChart, this.grow = false});

  final InsightNote note;
  final VoidCallback? onOpenChart;

  /// Whether the three parts come in one after another.
  final bool grow;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: hx.onSurfaceVariant,
      height: 1.35,
    );
    final filled = note.confidence == Confidence.solid ? 3 : 2;

    final parts = <Widget>[
      Center(
        child: context.hxLook.showsDoodles
            ? const HxDoodle(HxDoodleId.whatDoesThisMean, size: 120)
            : Icon(
                Icons.lightbulb_outline_rounded,
                size: 40,
                color: hx.secondary,
              ),
      ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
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
        ],
      ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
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
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < parts.length; i++) ...[
          if (i > 0) SizedBox(height: i == 1 ? 12 : 16),
          grow ? HxGrowIn(order: i, child: parts[i]) : parts[i],
        ],
      ],
    );
  }
}
