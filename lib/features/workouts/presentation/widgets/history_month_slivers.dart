import 'package:flutter/material.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/workouts/domain/history_months.dart';
import 'package:intl/intl.dart';

/// The history list as one sliver group per month: a pinned "December 2026"
/// header with the month's workout count and trained time, then its rows. The
/// next month's header pushes the previous one off as it arrives.
///
/// [rows] builds a sliver for one month's items (a list on a phone, a grid on
/// a wide window).
List<Widget> historyMonthSlivers<T>({
  required List<HistoryMonth<T>> months,
  required Widget Function(HistoryMonth<T> month) rows,
}) => [
  for (final month in months)
    SliverMainAxisGroup(
      slivers: [
        SliverPersistentHeader(
          pinned: true,
          delegate: _MonthHeaderDelegate(
            label: DateFormat('MMMM yyyy').format(month.month),
            summary:
                '${month.count} ${month.count == 1 ? 'workout' : 'workouts'}'
                ' · ${formatTrainedTime(month.totalTime)}',
          ),
        ),
        rows(month),
      ],
    ),
];

class _MonthHeaderDelegate extends SliverPersistentHeaderDelegate {
  const _MonthHeaderDelegate({required this.label, required this.summary});

  final String label;
  final String summary;

  static const double _height = 44;

  @override
  double get minExtent => _height;
  @override
  double get maxExtent => _height;

  @override
  bool shouldRebuild(_MonthHeaderDelegate old) =>
      old.label != label || old.summary != summary;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final hx = context.hx;
    final theme = Theme.of(context);
    return Semantics(
      header: true,
      child: Container(
        key: ValueKey('history-month-$label'),
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        decoration: BoxDecoration(
          color: overlapsContent
              ? hx.background.withValues(alpha: 0.92)
              : Colors.transparent,
          border: overlapsContent
              ? Border(
                  bottom: BorderSide(
                    color: hx.outlineVariant.withValues(alpha: 0.35),
                  ),
                )
              : null,
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: HxSpace.x3),
            Flexible(
              child: Text(
                summary,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(color: hx.secondary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
