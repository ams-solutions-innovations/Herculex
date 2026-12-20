import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/design_system/theme/haptics.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/dashboard/application/dashboard_providers.dart';
import 'package:herculex/features/dashboard/domain/calendar_day_summary.dart';
import 'package:herculex/features/dashboard/presentation/widgets/calendar_day_details.dart';
import 'package:herculex/features/settings/application/first_weekday_provider.dart';
import 'package:intl/intl.dart';

/// The month behind the Home calendar card: what was trained and what is
/// planned, and the tapped day's workouts under it.
class WorkoutCalendarView extends ConsumerStatefulWidget {
  const WorkoutCalendarView({super.key});

  @override
  ConsumerState<WorkoutCalendarView> createState() =>
      _WorkoutCalendarViewState();
}

class _WorkoutCalendarViewState extends ConsumerState<WorkoutCalendarView> {
  /// Opens on the day the card shows; the month shown is the one it is in.
  late DateTime _selected = ref.read(calendarSelectedDateProvider);

  void _select(DateTime date) {
    Haptics.light();
    setState(() => _selected = date);
  }

  /// Lands on today in this month, on the 1st in any other.
  void _shiftMonth(int months) {
    final first = DateTime(_selected.year, _selected.month + months);
    final today = ref.read(localDayProvider);
    _select(
      first.year == today.year && first.month == today.month ? today : first,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final today = ref.watch(localDayProvider);
    final last = DateTime(_selected.year, _selected.month + 1, 0);
    final firstWeekday = ref.watch(firstWeekdayProvider);
    final weeks = <(DateTime, List<CalendarDaySummary>?)>[
      for (
        var weekStart = calendarWeekStart(
          DateTime(_selected.year, _selected.month),
          firstWeekday,
        );
        !weekStart.isAfter(last);
        weekStart = weekStart.addDays(7)
      )
        (
          weekStart,
          ref.watch(weekCalendarSummaryProvider(weekStart)).valueOrNull,
        ),
    ];
    final day = ref
        .watch(
          weekCalendarSummaryProvider(
            calendarWeekStart(_selected, firstWeekday),
          ),
        )
        .valueOrNull
        ?.where((s) => DateUtils.isSameDay(s.date, _selected))
        .firstOrNull;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Calendar'),
        actions: [
          TextButton(
            onPressed: () => _select(ref.read(localDayProvider)),
            child: const Text('Today'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(HxSpace.x4),
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Previous month',
                icon: const Icon(Icons.chevron_left),
                onPressed: () => _shiftMonth(-1),
              ),
              Expanded(
                child: Text(
                  DateFormat('MMMM yyyy').format(_selected),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge,
                ),
              ),
              IconButton(
                tooltip: 'Next month',
                icon: const Icon(Icons.chevron_right),
                onPressed: () => _shiftMonth(1),
              ),
            ],
          ),
          const SizedBox(height: HxSpace.x2),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragEnd: (details) {
              final velocity = details.primaryVelocity ?? 0;
              if (velocity.abs() < 200) return;
              _shiftMonth(velocity > 0 ? -1 : 1);
            },
            child: Column(
              children: [
                Row(
                  children: [
                    for (final letter in weekdayLettersFrom(firstWeekday))
                      Expanded(
                        child: Text(
                          letter,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.labelSmall,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: HxSpace.x2),
                for (final (weekStart, summaries) in weeks)
                  Row(
                    children: [
                      for (var i = 0; i < 7; i++)
                        Expanded(
                          child: _DayCell(
                            date: weekStart.addDays(i),
                            mark: summaries?[i].mark ?? CalendarDayMark.none,
                            inMonth:
                                weekStart.addDays(i).month == _selected.month,
                            isToday: DateUtils.isSameDay(
                              weekStart.addDays(i),
                              today,
                            ),
                            selected: DateUtils.isSameDay(
                              weekStart.addDays(i),
                              _selected,
                            ),
                            onTap: () => _select(weekStart.addDays(i)),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(height: HxSpace.x4),
          if (day != null) CalendarDayDetails(summary: day),
        ],
      ),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.date,
    required this.mark,
    required this.inMonth,
    required this.isToday,
    required this.selected,
    required this.onTap,
  });

  final DateTime date;
  final CalendarDayMark mark;
  final bool inMonth;
  final bool isToday;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    return Semantics(
      button: true,
      selected: selected,
      label: '${DateFormat('MMMM d').format(date)}, ${calendarMarkLabel(mark)}',
      excludeSemantics: true,
      child: GestureDetector(
        key: ValueKey('calendar-day-${DateFormat('yyyy-MM-dd').format(date)}'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Opacity(
          opacity: inMonth ? 1 : 0.35,
          child: Container(
            margin: const EdgeInsets.all(2),
            padding: const EdgeInsets.symmetric(vertical: HxSpace.x2),
            decoration: BoxDecoration(
              color: selected
                  ? hx.primaryContainer.withValues(alpha: 0.4)
                  : null,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: selected
                    ? hx.primary
                    : isToday
                    ? hx.primary.withValues(alpha: 0.5)
                    : Colors.transparent,
              ),
            ),
            child: Column(
              children: [
                Text(
                  '${date.day}',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: isToday || selected
                        ? FontWeight.bold
                        : FontWeight.w500,
                    color: isToday ? hx.primary : hx.onSurface,
                  ),
                ),
                const SizedBox(height: HxSpace.x1),
                SizedBox(
                  height: 8,
                  child: Center(child: CalendarMarkDot(mark)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
