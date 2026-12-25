import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_models.dart';
import 'package:herculex/features/coach/domain/coach_item.dart';
import 'package:herculex/features/coach/presentation/widgets/coach_action_button.dart';
import 'package:herculex/features/coach/presentation/widgets/coach_look.dart';

/// Today's call: one move each, with the button that does it.
class BriefCallsList extends StatelessWidget {
  const BriefCallsList({super.key, required this.calls});

  final List<CoachItem> calls;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (var i = 0; i < calls.length; i++) ...[
        if (i > 0) const SizedBox(height: HxSpace.x3),
        _CallCard(call: calls[i]),
      ],
    ],
  );
}

class _CallCard extends StatelessWidget {
  const _CallCard({required this.call});

  final CoachItem call;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final (name, color) = coachLook(context, call);

    return HxCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            name.toUpperCase(),
            style: theme.textTheme.labelSmall?.copyWith(
              color: context.hxTextOn(color),
              letterSpacing: 1,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: HxSpace.x2),
          Text(
            call.headline,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          if (call.body.isNotEmpty) ...[
            const SizedBox(height: HxSpace.x1),
            Text(
              call.body,
              style: theme.textTheme.bodyMedium?.copyWith(color: hx.secondary),
            ),
          ],
          const SizedBox(height: HxSpace.x3),
          if (call.done)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.check_circle_rounded, size: 18, color: hx.success),
                const SizedBox(width: HxSpace.x2),
                Text(
                  _doneLabel(call),
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: hx.success,
                  ),
                ),
              ],
            )
          else if (call.action case final action?)
            CoachActionButton(action: action),
        ],
      ),
    );
  }

  static String _doneLabel(CoachItem call) => switch (call.domain) {
    CoachDomain.sleep => 'Reminder set',
    CoachDomain.food => 'Done for today',
    _ => 'Sorted',
  };
}

/// What to expect if today's calls are followed.
class BriefOutlookCard extends StatelessWidget {
  const BriefOutlookCard({
    super.key,
    required this.expectations,
    required this.calls,
  });

  final Expectations expectations;
  final List<DailyCall> calls;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final done = calls.where((c) => c.done).length;
    final title = switch (calls.length) {
      3 => 'If all three go well',
      2 => 'If both go well',
      _ => 'If it goes well',
    };

    return HxCard(
      accent: hx.success,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                '$done of ${calls.length} done',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: hx.secondary,
                ),
              ),
            ],
          ),
          for (final line in expectations.lines) ...[
            const SizedBox(height: HxSpace.x4),
            Text(
              line.when.toUpperCase(),
              style: theme.textTheme.labelSmall?.copyWith(
                color: hx.secondary,
                letterSpacing: 1,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: HxSpace.x1),
            Text(line.text, style: theme.textTheme.bodyLarge),
          ],
          const SizedBox(height: HxSpace.x4),
          Text(
            expectations.basis,
            style: theme.textTheme.bodySmall?.copyWith(color: hx.secondary),
          ),
        ],
      ),
    );
  }
}
