import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/design_system/theme/haptics.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/dashboard/application/dashboard_providers.dart';
import 'package:herculex/features/dashboard/domain/calendar_day_summary.dart';
import 'package:herculex/features/dashboard/presentation/widgets/dashboard_shared.dart';
import 'package:herculex/features/programs/domain/schedule_status.dart';
import 'package:herculex/features/programs/domain/session_completion.dart';
import 'package:herculex/features/workout_report/application/workout_report_providers.dart';
import 'package:herculex/features/workouts/domain/workout_icon_generator.dart';
import 'package:intl/intl.dart';

/// Colour of a session that was trained but not to the end.
const _partialColor = Color(0xFFFFCC00);
const _doneColor = Color(0xFF34C759);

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
      accent: hx.domainTraining,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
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
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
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

class _CalendarBody extends ConsumerWidget {
  const _CalendarBody({required this.selectedDate, required this.mode});

  final DateTime selectedDate;
  final CalendarViewMode mode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final weekAsync = ref.watch(weekCalendarSummaryProvider(selectedDate));
    return weekAsync.when(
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
          orElse: () => summaries.firstWhere(
            (s) => s.isToday,
            orElse: () => summaries.first,
          ),
        );
        if (mode == CalendarViewMode.day) {
          return Column(
            children: [
              _DayNavigator(summary: selected, selectedDate: selectedDate),
              const SizedBox(height: 12),
              _DayDetails(summary: selected),
            ],
          );
        }
        return Column(
          children: [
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
            _DayDetails(summary: selected),
          ],
        );
      },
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
          '${DateFormat('EEEE d').format(summary.date)}, ${_markLabel(summary.mark)}',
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
              SizedBox(height: 8, child: Center(child: _MarkDot(summary.mark))),
            ],
          ),
        ),
      ),
    );
  }

  static String _markLabel(CalendarDayMark mark) => switch (mark) {
    CalendarDayMark.done => 'workout done',
    CalendarDayMark.planned => 'workout planned',
    CalendarDayMark.skipped => 'workout skipped',
    CalendarDayMark.none => 'rest day',
  };
}

/// Green = trained, primary = still to train, hollow ring = skipped, faint
/// dot = rest day.
class _MarkDot extends StatelessWidget {
  const _MarkDot(this.mark);

  final CalendarDayMark mark;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    return switch (mark) {
      CalendarDayMark.done => _dot(6, _doneColor),
      CalendarDayMark.planned => _dot(6, hx.primary),
      CalendarDayMark.skipped => Container(
        width: 7,
        height: 7,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: hx.secondary, width: 1.4),
        ),
      ),
      CalendarDayMark.none => _dot(4, hx.outlineVariant.withValues(alpha: 0.5)),
    };
  }

  static Widget _dot(double size, Color color) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

class _DayNavigator extends ConsumerWidget {
  const _DayNavigator({required this.summary, required this.selectedDate});

  final CalendarDaySummary summary;
  final DateTime selectedDate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    void shift(int days) {
      Haptics.light();
      ref.read(calendarSelectedDateProvider.notifier).state = DateTime(
        selectedDate.year,
        selectedDate.month,
        selectedDate.day + days,
      );
    }

    return Row(
      children: [
        IconButton(
          tooltip: 'Previous day',
          icon: const Icon(Icons.chevron_left),
          onPressed: () => shift(-1),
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
          onPressed: () => shift(1),
        ),
      ],
    );
  }
}

class _DayDetails extends ConsumerWidget {
  const _DayDetails({required this.summary});

  final CalendarDaySummary summary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final dateStr = DateFormat('EEEE, MMM d').format(summary.date);
    // Sessions already listed through their schedule are not listed twice.
    final linkedSessions = {
      for (final e in summary.scheduled) e.schedule.completedSessionId,
    };
    final looseSessions = summary.completedSessions
        .where((s) => !linkedSessions.contains(s.id))
        .toList();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: hx.surfaceContainer,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            summary.isToday ? 'Today · $dateStr' : dateStr,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          if (summary.isRestDay)
            Text(
              'Rest day — nothing scheduled.',
              style: theme.textTheme.bodySmall?.copyWith(color: hx.secondary),
            )
          else if (summary.isSkipped)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                'Skipped — this is a rest day now.',
                style: theme.textTheme.bodySmall?.copyWith(color: hx.secondary),
              ),
            ),
          for (final entry in summary.scheduled) _ScheduleRow(entry: entry),
          for (final session in looseSessions)
            () {
              final title = (session.name?.trim().isNotEmpty ?? false)
                  ? session.name!.trim()
                  : (session.notes?.trim().isNotEmpty ?? false)
                  ? session.notes!.trim()
                  : 'Workout';
              final icon = WorkoutIconGenerator.resolveSessionIcon(
                storedIcon: session.icon,
                sessionName: title,
              );
              return _SessionRow(
                title: title,
                icon: icon,
                time: DateFormat('HH:mm').format(session.startedAt),
                onTap: () => context.push(AppPaths.workoutHistory(session.id)),
              );
            }(),
        ],
      ),
    );
  }
}

/// A scheduled session: status icon, name, status. Opens the plan — or, once
/// trained, the logged workout.
class _ScheduleRow extends ConsumerWidget {
  const _ScheduleRow({required this.entry});

  final CalendarScheduleEntry entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final completion = entry.isDone
        ? (ref.watch(scheduleCompletionProvider).value?[entry.id])
        : null;
    final partial = SessionCompletion.isPartial(completion);
    final (IconData icon, Color color) = switch (entry.status) {
      ScheduleStatus.done when partial => (
        Icons.timelapse_rounded,
        _partialColor,
      ),
      ScheduleStatus.done => (Icons.check_circle_rounded, _doneColor),
      ScheduleStatus.skipped => (
        Icons.do_not_disturb_on_outlined,
        hx.secondary,
      ),
      ScheduleStatus.inProgress => (
        Icons.play_circle_fill_rounded,
        const Color(0xFFFF9F0A),
      ),
      _ => (Icons.schedule_rounded, hx.primary),
    };
    final status = partial
        ? 'Done · ${SessionCompletion.label(completion!)}'
        : ScheduleStatus.label(entry.status);
    final sessionId = entry.schedule.completedSessionId;
    final entryIcon =
        WorkoutIconGenerator.normalizeIcon(entry.icon) ??
        WorkoutIconGenerator.resolveProgramDayIcon(dayName: entry.title);

    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () {
        Haptics.selection();
        if (entry.isDone && sessionId != null) {
          context.push(AppPaths.workoutHistory(sessionId));
        } else {
          context.push(AppPaths.plannedWorkoutPreview(entry.id));
        }
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Icon(icon, color: color, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '$entryIcon ${entry.title}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: entry.isSkipped ? hx.secondary : null,
                  decoration: entry.isSkipped
                      ? TextDecoration.lineThrough
                      : null,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              status,
              style: theme.textTheme.labelSmall?.copyWith(
                color: color,
                fontWeight: FontWeight.w700,
              ),
            ),
            Icon(Icons.chevron_right, size: 18, color: hx.secondary),
          ],
        ),
      ),
    );
  }
}

/// A finished workout that was not part of the plan.
class _SessionRow extends StatelessWidget {
  const _SessionRow({
    required this.title,
    required this.icon,
    required this.time,
    required this.onTap,
  });

  final String title;
  final String icon;
  final String time;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            const Icon(Icons.check_circle_rounded, color: _doneColor, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '$icon $title',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              time,
              style: theme.textTheme.bodySmall?.copyWith(color: hx.secondary),
            ),
            Icon(Icons.chevron_right, size: 18, color: hx.secondary),
          ],
        ),
      ),
    );
  }
}
