import 'package:flutter/material.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/programs/domain/day_swap_planner.dart';
import 'package:intl/intl.dart';

/// Lists every session the swap moves before anything is written. True only
/// when the user confirms.
Future<bool> showSwapDaySheet(
  BuildContext context, {
  required DaySwapPlan plan,
  required DateTime today,
}) async =>
    await HxSheet.show<bool>(
      context,
      builder: (_) => SwapDaySheet(plan: plan, today: today),
    ) ??
    false;

class SwapDaySheet extends StatelessWidget {
  const SwapDaySheet({super.key, required this.plan, required this.today});

  final DaySwapPlan plan;
  final DateTime today;

  String _day(DateTime date) => switch (today.calendarDaysUntil(date)) {
    0 => 'Today',
    1 => 'Tomorrow',
    _ => DateFormat('EEE d MMM').format(date),
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final rest = plan.restDayUsed;

    return HxSheet(
      title: 'Swap to upper day',
      subtitle: 'Nothing changes until you confirm.',
      scrollable: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final move in plan.moves)
            Padding(
              padding: const EdgeInsets.only(bottom: HxSpace.x3),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    move.title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '${_day(move.from)} → ${_day(move.to)}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: hx.secondary,
                    ),
                  ),
                ],
              ),
            ),
          Text(
            rest == null
                ? 'No rest day is used.'
                : '${_day(rest)} was a rest day. It takes a session now.',
            style: theme.textTheme.bodySmall?.copyWith(color: hx.secondary),
          ),
          const SizedBox(height: HxSpace.x4),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('Cancel'),
                ),
              ),
              const SizedBox(width: HxSpace.x3),
              Expanded(
                child: FilledButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('Move sessions'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
