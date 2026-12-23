import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/hx_tint.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/analytics/domain/insights/confidence.dart';
import 'package:herculex/features/analytics/presentation/widgets/insight_note_card.dart';

/// How sure the design lets a chart be about sessions from [first] to [last].
/// Standard states it whatever the span.
Confidence insightLevel(
  BuildContext context,
  DateTime? first,
  DateTime? last,
) => context.hxLook.insightNotes
    ? confidenceForSessions(first, last)
    : Confidence.solid;

/// [child] is what a chart reads into its points. Sage holds it back under two
/// weeks and marks it as early under six.
class InsightFloor extends StatelessWidget {
  const InsightFloor({
    super.key,
    required this.first,
    required this.last,
    required this.since,
    required this.child,
  });

  final DateTime? first;
  final DateTime? last;

  /// What the sessions need to have, as in "with sleep".
  final String since;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      switch (insightLevel(context, first, last)) {
        Confidence.hidden => Text(
          'Shown after 2 weeks of sessions $since.',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: context.hx.onSurfaceVariant),
        ),
        Confidence.early => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InsightBadge('Early pattern', on: HxTint.fillOf(context)),
            const SizedBox(height: 8),
            child,
          ],
        ),
        Confidence.solid => child,
      };
}
