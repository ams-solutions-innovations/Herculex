import 'package:flutter/material.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/design_system/components/glass_container.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/sleep/domain/sleep_duration_format.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_section_title.dart';
import 'package:intl/intl.dart';

/// The average night of the seven ending [end], against the seven before.
class SleepWeekAverageCard extends StatelessWidget {
  const SleepWeekAverageCard({
    super.key,
    required this.end,
    required this.thisWeek,
    required this.lastWeek,
  });

  final DateTime end;

  /// Hours of each recorded night of the two weeks; empty when none.
  final List<double> thisWeek;
  final List<double> lastWeek;

  static double? _mean(List<double> v) =>
      v.isEmpty ? null : v.reduce((a, b) => a + b) / v.length;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final average = _mean(thisWeek);
    final before = _mean(lastWeek);
    final from = end.addDays(-6);
    final range = from.month == end.month
        ? '${from.day}–${DateFormat('d MMM').format(end)}'
        : '${DateFormat('d MMM').format(from)} – '
              '${DateFormat('d MMM').format(end)}';
    String? change;
    if (average != null && before != null) {
      final minutes = ((average - before) * 60).round();
      change = minutes.abs() < 5
          ? 'About the same as the week before'
          : '${formatSleepMinutes(minutes.abs())} '
                '${minutes > 0 ? 'more' : 'less'} than the week before';
    }

    return GlassContainer(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SleepSectionTitle(
            'THIS WEEK',
            trailing: Text(
              range,
              style: theme.textTheme.bodySmall?.copyWith(
                color: hx.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Average asleep',
            style: theme.textTheme.bodySmall?.copyWith(
              color: hx.onSurfaceVariant,
            ),
          ),
          Text(
            average == null ? '--' : formatSleepDuration(average),
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          if (change != null) Text(change, style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}
