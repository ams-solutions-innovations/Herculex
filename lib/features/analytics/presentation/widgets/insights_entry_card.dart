import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

/// The way into Insights from Home and Labs. It reads nothing, so it costs
/// the pages that carry it nothing.
class InsightsEntryCard extends StatelessWidget {
  const InsightsEntryCard({super.key, this.gapBelow = HxSpace.x6});

  final double gapBelow;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final tile = context.hxBlock(HxBlock.sand);
    final mark = context.hxInk(hx.primary, on: tile);

    return Padding(
      padding: EdgeInsets.only(bottom: gapBelow),
      child: HxCard(
        accent: tile == null ? hx.primary : null,
        fill: tile,
        padding: const EdgeInsets.all(HxSpace.x4),
        onTap: () => context.push(AppRoutes.insights),
        child: Row(
          children: [
            Icon(Icons.insights_rounded, color: mark),
            const SizedBox(width: HxSpace.x3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Insights',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    "Today's call and where you're heading",
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: hx.secondary,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: hx.secondary),
          ],
        ),
      ),
    );
  }
}
