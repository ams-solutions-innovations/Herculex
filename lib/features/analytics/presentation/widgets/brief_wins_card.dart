import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_models.dart';

/// Wins one at a time: celebrate, then the next.
class BriefWinsCard extends StatefulWidget {
  const BriefWinsCard({super.key, required this.wins});

  final List<Win> wins;

  @override
  State<BriefWinsCard> createState() => _BriefWinsCardState();
}

class _BriefWinsCardState extends State<BriefWinsCard> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final count = widget.wins.length;
    final index = _index % count;
    final win = widget.wins[index];

    return HxCard(
      accent: hx.primary,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Well done!',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            "Recently you've…",
            style: theme.textTheme.bodySmall?.copyWith(color: hx.secondary),
          ),
          const SizedBox(height: HxSpace.x4),
          Text(
            win.title,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: hx.primary,
            ),
          ),
          const SizedBox(height: HxSpace.x1),
          Text(win.line, style: theme.textTheme.bodyMedium),
          if (count > 1) ...[
            const SizedBox(height: HxSpace.x3),
            Row(
              children: [
                for (var i = 0; i < count; i++)
                  Container(
                    width: 6,
                    height: 6,
                    margin: const EdgeInsets.only(right: HxSpace.x1),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i == index ? hx.primary : hx.outlineVariant,
                    ),
                  ),
                // Takes the rest of the row, so large text wraps in it.
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => setState(() => _index++),
                      child: const Text('Next win →'),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
