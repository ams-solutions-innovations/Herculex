import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/design_system/theme/haptics.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/dashboard/application/dashboard_providers.dart';
import 'package:herculex/features/dashboard/domain/calendar_day_summary.dart';
import 'package:herculex/features/dashboard/presentation/widgets/calendar_day_details.dart';
import 'package:herculex/features/dashboard/presentation/widgets/dashboard_shared.dart';
import 'package:herculex/features/settings/application/first_weekday_provider.dart';
import 'package:intl/intl.dart';

/// Interactive Workout Calendar widget on the dashboard (§18).
/// Offers Day and Week view toggle modes for viewing scheduled workouts and completed sessions.
class WorkoutCalendarCard extends ConsumerWidget {
  const WorkoutCalendarCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final viewMode = ref.watch(calendarViewModeProvider);
    final selectedDate = ref.watch(calendarSelectedDateProvider);

    return dashboardCard(
      // A dense grid: Sage keeps it a white card.
      accent: context.hxLook.tintedCards ? null : hx.domainTraining,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Semantics(
                  button: true,
                  hint: 'Opens the month',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () {
                      Haptics.selection();
                      context.push(AppRoutes.workoutCalendar);
                    },
                    child: Row(
                      children: [
                        Icon(
                          Icons.calendar_month_rounded,
                          color: hx.primary,
                          size: 22,
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'Workout Calendar',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                            maxLines: context.hxLook.tintedCards ? 2 : 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Icon(
                          Icons.chevron_right,
                          color: hx.secondary,
                          size: 20,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // Segmented view switcher (Day vs Week)
              Container(
                decoration: BoxDecoration(
                  color: hx.surfaceContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                padding: const EdgeInsets.all(2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _ModeButton(
                      label: 'Week',
                      mode: CalendarViewMode.week,
                      active: viewMode == CalendarViewMode.week,
                    ),
                    _ModeButton(
                      label: 'Day',
                      mode: CalendarViewMode.day,
                      active: viewMode == CalendarViewMode.day,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _CalendarBody(selectedDate: selectedDate, mode: viewMode),
        ],
      ),
    );
  }
}

class _ModeButton extends ConsumerWidget {
  const _ModeButton({
    required this.label,
    required this.mode,
    required this.active,
  });

  final String label;
  final CalendarViewMode mode;
  final bool active;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hx = context.hx;
    return GestureDetector(
      onTap: () {
        Haptics.light();
        ref.read(calendarViewModeProvider.notifier).state = mode;
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: active ? hx.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: active ? hx.onPrimary : hx.secondary,
          ),
        ),
      ),
    );
  }
}

/// Moves the shown day by [days] calendar days.
void _shiftDays(WidgetRef ref, int days) {
  Haptics.light();
  final notifier = ref.read(calendarSelectedDateProvider.notifier);
  notifier.state = notifier.state.addDays(days);
}

void _showToday(WidgetRef ref) {
  Haptics.light();
  ref.read(calendarSelectedDateProvider.notifier).state = ref.read(
    localDayProvider,
  );
}

class _CalendarBody extends ConsumerWidget {
  const _CalendarBody({required this.selectedDate, required this.mode});

  final DateTime selectedDate;
  final CalendarViewMode mode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final firstWeekday = ref.watch(firstWeekdayProvider);
    final weekStart = calendarWeekStart(selectedDate, firstWeekday);
    final today = ref.watch(localDayProvider);
    // The weeks either side are read ahead, so a swipe has no spinner.
    ref.watch(weekCalendarSummaryProvider(weekStart.addDays(-7)));
    ref.watch(weekCalendarSummaryProvider(weekStart.addDays(7)));
    final weekAsync = ref.watch(weekCalendarSummaryProvider(weekStart));
    final step = mode == CalendarViewMode.week ? 7 : 1;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragEnd: (details) {
        final velocity = details.primaryVelocity ?? 0;
        if (velocity.abs() < 200) return;
        _shiftDays(ref, velocity > 0 ? -step : step);
      },
      child: weekAsync.when(
        loading: () => const Center(
          child: Padding(
            padding: EdgeInsets.all(16),
            child: CircularProgressIndicator(),
          ),
        ),
        error: (e, _) => Text(
          'The calendar could not be loaded.',
          style: TextStyle(color: context.hx.secondary),
        ),
        data: (summaries) {
          final selected = summaries.firstWhere(
            (s) => DateUtils.isSameDay(s.date, selectedDate),
            orElse: () => summaries.first,
          );
          if (mode == CalendarViewMode.day) {
            return Column(
              children: [
                _DayNavigator(summary: selected, selectedDate: selectedDate),
                if (!DateUtils.isSameDay(selectedDate, today))
                  const _TodayButton(),
                const SizedBox(height: 12),
                CalendarDayDetails(summary: selected),
              ],
            );
          }
          return Column(
            children: [
              _WeekNavigator(
                weekStart: weekStart,
                isThisWeek: DateUtils.isSameDay(
                  weekStart,
                  calendarWeekStart(today, firstWeekday),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (final day in summaries)
                    Expanded(
                      child: _DayPill(
                        summary: day,
                        selected: DateUtils.isSameDay(day.date, selectedDate),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              CalendarDayDetails(summary: selected),
            ],
          );
        },
      ),
    );
  }
}

class _TodayButton extends ConsumerWidget {
  const _TodayButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      TextButton(onPressed: () => _showToday(ref), child: const Text('Today'));
}

/// "‹ Dec 7 – 13 ›", with Today once another week is shown.
class _WeekNavigator extends ConsumerWidget {
  const _WeekNavigator({required this.weekStart, required this.isThisWeek});

  final DateTime weekStart;
  final bool isThisWeek;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sunday = weekStart.addDays(6);
    final from = DateFormat('MMM d').format(weekStart);
    final to = weekStart.month == sunday.month
        ? '${sunday.day}'
        : DateFormat('MMM d').format(sunday);
    return Row(
      children: [
        IconButton(
          tooltip: 'Previous week',
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.chevron_left),
          onPressed: () => _shiftDays(ref, -7),
        ),
        Expanded(
          child: Text(
            '$from – $to',
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
          ),
        ),
        IconButton(
          tooltip: 'Next week',
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.chevron_right),
          onPressed: () => _shiftDays(ref, 7),
        ),
        if (!isThisWeek) const _TodayButton(),
      ],
    );
  }
}

class _DayPill extends ConsumerWidget {
  const _DayPill({required this.summary, required this.selected});

  final CalendarDaySummary summary;
  final bool selected;

  static const _letters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hx = context.hx;
    final background = selected
        ? hx.primaryContainer.withValues(alpha: 0.4)
        : hx.surfaceContainer;
    final border = selected
        ? hx.primary
        : summary.isToday
        ? hx.primary.withValues(alpha: 0.5)
        : Colors.transparent;

    return Semantics(
      button: true,
      selected: selected,
      label:
          '${DateFormat('EEEE d').format(summary.date)}, ${calendarMarkLabel(summary.mark)}',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: () {
          Haptics.light();
          ref.read(calendarSelectedDateProvider.notifier).state = summary.date;
        },
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 2),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: border, width: selected ? 1.5 : 1.0),
          ),
          child: Column(
            children: [
              Text(
                _letters[summary.date.weekday - 1],
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: selected ? hx.primary : hx.secondary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${summary.date.day}',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: summary.isToday || selected
                      ? FontWeight.bold
                      : FontWeight.w500,
                  color: summary.isToday ? hx.primary : hx.onSurface,
                ),
              ),
              const SizedBox(height: 6),
              SizedBox(
                height: 8,
                child: Center(child: CalendarMarkDot(summary.mark)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DayNavigator extends ConsumerWidget {
  const _DayNavigator({required this.summary, required this.selectedDate});

  final CalendarDaySummary summary;
  final DateTime selectedDate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Row(
      children: [
        IconButton(
          tooltip: 'Previous day',
          icon: const Icon(Icons.chevron_left),
          onPressed: () => _shiftDays(ref, -1),
        ),
        Expanded(
          child: Column(
            children: [
              Text(
                summary.isToday
                    ? 'Today'
                    : DateFormat('EEEE').format(selectedDate),
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                DateFormat('MMM d, yyyy').format(selectedDate),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: context.hx.secondary,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Next day',
          icon: const Icon(Icons.chevron_right),
          onPressed: () => _shiftDays(ref, 1),
        ),
      ],
    );
  }
}
