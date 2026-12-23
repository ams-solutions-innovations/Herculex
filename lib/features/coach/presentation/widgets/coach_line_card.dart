import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/analytics/presentation/widgets/insights_entry_card.dart';
import 'package:herculex/features/coach/application/coach_providers.dart';
import 'package:herculex/features/coach/domain/coach_item.dart';
import 'package:herculex/features/coach/presentation/widgets/coach_action_button.dart';
import 'package:herculex/features/coach/presentation/widgets/coach_look.dart';
import 'package:herculex/features/coach/presentation/widgets/coach_records_shown.dart';

/// One line at the top of Home: the day's subject, the same one Insights
/// leads with, and its button. With nothing to say it is the way into
/// Insights, as it was before.
class CoachLineCard extends ConsumerWidget {
  const CoachLineCard({super.key, this.gapBelow = HxSpace.x6});

  final double gapBelow;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final subject = ref.watch(coachDayProvider).valueOrNull?.subject;
    if (subject == null) return InsightsEntryCard(gapBelow: gapBelow);
    return CoachRecordsShown(
      child: Padding(
        padding: EdgeInsets.only(bottom: gapBelow),
        child: _Line(item: subject),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.item});

  final CoachItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final (name, color) = coachLook(context, item);
    final tile = context.hxBlock(coachBlock(item.domain));

    final card = HxCard(
      accent: tile == null ? color : null,
      fill: tile,
      padding: const EdgeInsets.all(HxSpace.x4),
      // The card leads to the story when there is one, the page when not.
      onTap: () => context.push(
        item.hasStory ? AppRoutes.insightsStory : AppRoutes.insights,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            name.toUpperCase(),
            style: theme.textTheme.labelSmall?.copyWith(
              color: context.hxInk(color, on: tile),
              letterSpacing: 1,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: HxSpace.x1),
          Text(
            item.headline,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              height: 1.2,
            ),
          ),
          if (item.body.isNotEmpty) ...[
            const SizedBox(height: HxSpace.x1),
            Text(
              item.body,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(color: hx.secondary),
            ),
          ],
          if (item.action case final action?) ...[
            const SizedBox(height: HxSpace.x3),
            CoachActionButton(action: action),
          ],
        ],
      ),
    );
    if (tile == null) return card;

    // The mint tonal button would melt into the food tile: paper instead.
    return Theme(
      data: theme.copyWith(
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: hx.surfaceContainer,
            foregroundColor: hx.onSurface,
          ).merge(theme.filledButtonTheme.style),
        ),
      ),
      child: card,
    );
  }
}
