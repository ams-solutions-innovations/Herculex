import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/analytics/presentation/widgets/brief_action_button.dart';
import 'package:herculex/features/coach/domain/coach_item.dart';

/// The one button a coach item comes with: it does the thing.
class CoachActionButton extends StatelessWidget {
  const CoachActionButton({super.key, required this.action});

  final CoachAction action;

  @override
  Widget build(BuildContext context) => switch (action) {
    CoachBriefAction(:final brief) => BriefActionButton(action: brief),
    CoachOpenRoute(:final label, :final path) =>
      // The tonal fill vanished into Sage's tinted tiles.
      (context.hxLook.tintedCards ? FilledButton.new : FilledButton.tonal)(
        onPressed: () => context.push(path),
        child: Text(label),
      ),
  };
}
