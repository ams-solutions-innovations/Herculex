import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/core/utils/clock_format.dart';
import 'package:herculex/design_system/theme/haptics.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/dashboard/domain/calendar_day_summary.dart';
import 'package:herculex/features/programs/domain/schedule_status.dart';
import 'package:herculex/features/programs/domain/session_completion.dart';
import 'package:herculex/features/workout_report/application/workout_report_providers.dart';
import 'package:herculex/features/workouts/domain/workout_icon_generator.dart';
import 'package:intl/intl.dart';

/// Colour of a session that was trained but not to the end.
Color _partialColor(BuildContext context) =>
    context.hxSwap(const Color(0xFFFFCC00), (hx) => hx.warning);

Color _doneColor(BuildContext context) =>
    context.hxSwap(const Color(0xFF34C759), (hx) => hx.success);

/// The first day of [date]'s week, where weeks start on [firstWeekday]
/// (Settings → Workouts → First day of the week). The key the week summaries
/// are read by.
DateTime calendarWeekStart(DateTime date, int firstWeekday) =>
    date.weekStart(firstWeekday: firstWeekday);

/// What a day's mark says aloud.
String calendarMarkLabel(CalendarDayMark mark) => switch (mark) {
  CalendarDayMark.done => 'workout done',
  CalendarDayMark.planned => 'workout planned',
  CalendarDayMark.skipped => 'workout skipped',
  CalendarDayMark.none => 'rest day',
};

/// Green = trained, primary = still to train, hollow ring = skipped, faint
/// dot = rest day.
class CalendarMarkDot extends StatelessWidget {
  const CalendarMarkDot(this.mark, {super.key});

  final CalendarDayMark mark;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    return switch (mark) {
      CalendarDayMark.done => _dot(6, _doneColor(context)),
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

/// One day: what was planned and trained, each row opening its own screen.
class CalendarDayDetails extends ConsumerWidget {
  const CalendarDayDetails({super.key, required this.summary});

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
                time: formatClockTime(context, session.startedAt),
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
        _partialColor(context),
      ),
      ScheduleStatus.done => (Icons.check_circle_rounded, _doneColor(context)),
      ScheduleStatus.skipped => (
        Icons.do_not_disturb_on_outlined,
        hx.secondary,
      ),
      ScheduleStatus.inProgress => (
        Icons.play_circle_fill_rounded,
        context.hxSwap(const Color(0xFFFF9F0A), (hx) => hx.warning),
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
            Icon(
              Icons.check_circle_rounded,
              color: _doneColor(context),
              size: 18,
            ),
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
