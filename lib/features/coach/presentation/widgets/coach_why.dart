import 'package:flutter/material.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/coach/domain/coach_item.dart';
import 'package:herculex/features/coach/domain/coach_plain_words.dart';
import 'package:herculex/features/coach/presentation/widgets/coach_action_button.dart';

/// The foot of a coach card: its button and, when there is more to tell, a
/// "Why?" that unfolds the numbers and explains the terms in them.
class CoachCardFoot extends StatefulWidget {
  const CoachCardFoot({super.key, required this.item});

  final CoachItem item;

  @override
  State<CoachCardFoot> createState() => _CoachCardFootState();
}

class _CoachCardFootState extends State<CoachCardFoot> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final action = widget.item.action;
    final detail = widget.item.detail;
    if (action == null && detail == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final small = theme.textTheme.bodySmall?.copyWith(
      color: context.hx.secondary,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: HxSpace.x2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (action != null) CoachActionButton(action: action),
            if (detail != null)
              TextButton(
                onPressed: () => setState(() => _open = !_open),
                child: Text(_open ? 'Less' : 'Why?'),
              ),
          ],
        ),
        if (_open && detail != null) ...[
          const SizedBox(height: HxSpace.x2),
          Text(detail, style: theme.textTheme.bodyMedium),
          for (final term in coachTermsIn(detail)) ...[
            const SizedBox(height: HxSpace.x2),
            Text(term, style: small),
          ],
        ],
      ],
    );
  }
}
