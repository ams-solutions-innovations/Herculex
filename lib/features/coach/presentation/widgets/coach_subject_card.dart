import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/coach/domain/coach_item.dart';
import 'package:herculex/features/coach/presentation/widgets/coach_action_button.dart';
import 'package:herculex/features/coach/presentation/widgets/coach_look.dart';

/// The day's subject when it has no story: what it is, and the button.
class CoachSubjectCard extends StatelessWidget {
  const CoachSubjectCard({super.key, required this.item});

  final CoachItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final (name, color) = coachLook(context, item);

    return HxCard(
      accent: color,
      padding: const EdgeInsets.all(HxSpace.x6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "TODAY'S SUBJECT · ${name.toUpperCase()}",
            style: theme.textTheme.labelSmall?.copyWith(
              color: context.hxTextOn(color),
              letterSpacing: 1,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: HxSpace.x3),
          if (item.body.isNotEmpty) ...[
            Text(
              item.body,
              style: theme.textTheme.bodyMedium?.copyWith(color: hx.secondary),
            ),
            const SizedBox(height: HxSpace.x2),
          ],
          Text(
            item.headline,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
              height: 1.15,
            ),
          ),
          if (item.action case final action?) ...[
            const SizedBox(height: HxSpace.x5),
            CoachActionButton(action: action),
          ],
        ],
      ),
    );
  }
}
