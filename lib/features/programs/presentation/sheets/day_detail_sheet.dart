import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/core/utils/clock_format.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/components/premium_button.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/theme/haptics.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/dashboard/application/dashboard_providers.dart';
import 'package:herculex/features/programs/application/programs_providers.dart';
import 'package:herculex/features/programs/data/programs_repository.dart';
import 'package:herculex/features/programs/domain/schedule_status.dart';
import 'package:herculex/features/programs/domain/scheduled_workout_row.dart';
import 'package:herculex/features/programs/domain/session_completion.dart';
import 'package:herculex/features/programs/presentation/sheets/own_workout_sheets.dart';
import 'package:herculex/features/programs/presentation/sheets/start_workout_adaptation.dart';
import 'package:herculex/features/programs/presentation/sheets/template_picker_sheet.dart';
import 'package:herculex/features/programs/presentation/sheets/template_scope_sheet.dart';
import 'package:herculex/features/programs/presentation/sheets/weekly_adaptation_sheet.dart';
import 'package:herculex/features/programs/presentation/widgets/session_tile.dart';
import 'package:herculex/features/shell/main_scaffold.dart';
import 'package:herculex/features/workout_report/application/workout_report_providers.dart';
import 'package:herculex/features/workouts/application/calendar_providers.dart';
import 'package:herculex/features/workouts/presentation/views/template_builder_view.dart';
import 'package:intl/intl.dart';

/// Everything you can do to one day of a block: see its sessions, attach or
/// swap templates, start, skip, move or delete.
class DayDetailSheet extends ConsumerStatefulWidget {
  const DayDetailSheet({
    super.key,
    required this.date,
    required this.programId,
    this.initialScheduleId,
    this.isPlanning = false,
  });

  final DateTime date;
  final int? programId;
  final bool isPlanning;

  /// When set, the matching session's card scrolls into view and renders
  /// with a highlighted border on open — the sheet still lists every
  /// session for the day (D-05); this only marks which one was tapped.
  final int? initialScheduleId;

  static Future<void> show(
    BuildContext context, {
    required DateTime date,
    required int? programId,
    int? initialScheduleId,
    bool isPlanning = false,
  }) {
    return HxSheet.show(
      context,
      builder: (_) => DayDetailSheet(
        date: date,
        programId: programId,
        initialScheduleId: initialScheduleId,
        isPlanning: isPlanning,
      ),
    );
  }

  @override
  ConsumerState<DayDetailSheet> createState() => _DayDetailSheetState();
}

class _DayDetailSheetState extends ConsumerState<DayDetailSheet> {
  final _highlightKey = GlobalKey();
  bool _didScrollToInitial = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final range = ScheduleRange.week(widget.date, programId: widget.programId);
    final byDate = ref.watch(scheduleByDateProvider(range));
    final iso = _iso(widget.date);
    final canAdd =
        widget.isPlanning ||
        iso.compareTo(_iso(ref.watch(clockProvider).now())) >= 0;
    final rows = sortedByStartTime(
      byDate.value?[iso] ?? const <ScheduledWorkoutRow>[],
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_didScrollToInitial) return;
      final context = _highlightKey.currentContext;
      if (context == null) return;
      Scrollable.ensureVisible(
        context,
        duration: const Duration(milliseconds: 300),
      );
      _didScrollToInitial = true;
    });

    return HxSheet(
      initialSize: 0.65,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            DateFormat('EEEE, MMMM d').format(widget.date),
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            rows.isEmpty
                ? 'Nothing scheduled'
                : rows.length == 1
                ? '1 session'
                : '${rows.length} sessions',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.secondary,
            ),
          ),
          const SizedBox(height: 20),
          if (rows.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 28),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  Icon(
                    Icons.bedtime_outlined,
                    size: 32,
                    color: AppColors.secondary,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    canAdd ? 'Nothing planned' : 'Rest day',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (canAdd) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Put one of your templates here,\nor drag a workout over from another day.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.secondary,
                      ),
                    ),
                  ],
                ],
              ),
            )
          else
            for (final row in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: row.id == widget.initialScheduleId
                    ? KeyedSubtree(
                        key: _highlightKey,
                        child: _SessionCard(row: row, highlighted: true),
                      )
                    : _SessionCard(row: row),
              ),
          if (canAdd) ...[
            if (rows.isEmpty) const SizedBox(height: 16),
            PremiumButton(
              expand: true,
              isPrimary: rows.isEmpty,
              text: rows.isEmpty ? 'Add a workout' : 'Add another workout',
              icon: Icons.add_rounded,
              onTap: () => addOwnWorkoutTo(context, ref, widget.date),
            ),
          ],
        ],
      ),
    );
  }

  static String _iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}

class _SessionCard extends ConsumerWidget {
  const _SessionCard({required this.row, this.highlighted = false});

  final ScheduledWorkoutRow row;

  /// True when this is the exact session the user tapped to open the sheet
  /// (`DayDetailSheet.initialScheduleId`) — renders a visually-distinguishable
  /// border so it's clear which of the day's sessions was selected.
  final bool highlighted;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final completion = row.isDone
        ? (ref.watch(scheduleCompletionProvider).value?[row.id])
        : null;
    final partial = SessionCompletion.isPartial(completion);
    final color = scheduleStatusColor(context, row.status, partial: partial);
    final adaptationReason = ref
        .watch(acceptedAdaptationReasonProvider(row.id))
        .valueOrNull;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: highlighted
              ? AppColors.primary
              : AppColors.outlineVariant.withValues(alpha: 0.4),
          width: highlighted ? 2 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  row.title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  partial
                      ? '${row.statusLabel} · ${SessionCompletion.label(completion!)}'
                      : row.statusLabel,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: context.hxInk(color, tint: 0.15),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            row.schedule.isOwnWorkout
                ? 'You put this here'
                : row.day == null
                ? 'Optional one-time workout'
                : '${row.phaseLabel} · Week ${(row.week?.weekIndex ?? 0) + 1} of ${(row.program?.weeks ?? 1)}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.secondary,
            ),
          ),
          if (adaptationReason != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Icon(Icons.tune_rounded, size: 16, color: AppColors.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Adapted this week: $adaptationReason',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          _contentRow(context, ref, theme),
          const SizedBox(height: 8),
          _timeRow(context, ref, theme),
          const SizedBox(height: 14),
          if (ScheduleStatus.isOpen(row.status) &&
              !row.isEmpty &&
              ref.watch(platformCapabilitiesProvider).hasLiveWorkout)
            Center(
              child: PremiumButton(
                text: row.isInProgress ? 'Resume workout' : 'Start workout',
                icon: Icons.play_arrow_rounded,
                onTap: () => _start(context, ref),
              ),
            ),
          const SizedBox(height: 8),
          Center(
            child: TextButton.icon(
              onPressed: () => _viewWorkout(context, ref),
              icon: const Icon(Icons.visibility_outlined, size: 18),
              label: const Text('View workout'),
            ),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _ActionChip(
                icon: Icons.library_books_outlined,
                label: row.isTemplateBacked
                    ? 'Change template'
                    : 'Use template',
                onTap: () => _assignTemplate(context, ref),
              ),
              _ActionChip(
                icon: Icons.add_circle_outline_rounded,
                label: 'New template',
                onTap: () => _createTemplate(context, ref),
              ),
              // An own workout is its template: change or delete it instead.
              if (row.isTemplateBacked && !row.schedule.isOwnWorkout)
                _ActionChip(
                  icon: Icons.link_off_rounded,
                  label: 'Unlink',
                  onTap: () => _unlink(context, ref),
                ),
              _ActionChip(
                icon: Icons.event_repeat_rounded,
                label: 'Move to…',
                onTap: () => _move(context, ref),
              ),
              if (row.status != ScheduleStatus.skipped)
                _ActionChip(
                  icon: Icons.block_rounded,
                  label: 'Skip',
                  onTap: () async {
                    final proposal = await ref
                        .read(weeklyAdaptationRepositoryProvider)
                        .proposeForSkippedWorkout(row.id);
                    if (!context.mounted) return;
                    if (proposal == null) {
                      await ref
                          .read(programsRepositoryProvider)
                          .setScheduleStatus(row.id, ScheduleStatus.skipped);
                      return;
                    }
                    await showWeeklyAdaptationSheet(
                      context,
                      repository: ref.read(weeklyAdaptationRepositoryProvider),
                      proposal: proposal,
                    );
                  },
                )
              else
                _ActionChip(
                  icon: Icons.undo_rounded,
                  label: 'Un-skip',
                  onTap: () => ref
                      .read(programsRepositoryProvider)
                      .setScheduleStatus(row.id, ScheduleStatus.planned),
                ),
              _ActionChip(
                icon: Icons.delete_outline_rounded,
                label: 'Delete',
                destructive: true,
                onTap: () => _delete(context, ref),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final repo = ref.read(programsRepositoryProvider);
    // Read before the first wait: deleting the row removes this card.
    final calendar = ref.read(calendarSyncEnabledProvider)
        ? ref.read(calendarServiceProvider)
        : null;
    final calendarId = ref.read(selectedCalendarIdProvider);
    final follows = await repo.hasFollowingOwnOccurrence(row.schedule);
    final later = follows ? const [] : await repo.laterOwnWorkouts(row.id);
    var ids = [row.id];
    var endSeries = false;
    if (follows || later.isNotEmpty) {
      if (!context.mounted) return;
      final all = await askDeleteLaterToo(
        context,
        follows ? null : later.length,
      );
      if (all == null) return;
      endSeries = all && follows;
      if (all && !follows) ids.addAll(later.map((other) => other.id));
    }
    if (endSeries) ids = await repo.endOwnWorkoutSeries(row.schedule);
    for (final id in ids) {
      if (!endSeries) await repo.deleteScheduledWorkout(id);
      unawaited(
        calendar?.deleteWorkoutFromCalendar(id, targetCalendarId: calendarId),
      );
    }
  }

  Widget _contentRow(BuildContext context, WidgetRef ref, ThemeData theme) {
    if (row.isTemplateBacked) {
      final count = row.exerciseCount;
      final countLabel = count == 1 ? '1 exercise' : '$count exercises';
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.primary.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(Icons.library_books, size: 16, color: AppColors.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    row.template!.name,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    row.schedule.isOwnWorkout
                        ? countLabel
                        : row.hasTemplateOverride
                        ? '$countLabel · this session only'
                        : '$countLabel · linked to every ${row.title} day',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: AppColors.secondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final count = row.exerciseCount;
    final countLabel = count == 1
        ? '1 exercise planned'
        : '$count exercises planned';
    final ink = row.isEmpty
        ? context.hxSwap(AppColors.tertiary, (hx) => hx.secondary)
        : AppColors.secondary;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: row.isEmpty
            ? AppColors.tertiary.withValues(alpha: 0.10)
            : AppColors.surfaceContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(
            row.isEmpty ? Icons.error_outline_rounded : Icons.fitness_center,
            size: 16,
            color: ink,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              row.isEmpty
                  ? 'No exercises yet — attach a template to fill this session.'
                  : countLabel,
              style: theme.textTheme.bodySmall?.copyWith(color: ink),
            ),
          ),
        ],
      ),
    );
  }

  Widget _timeRow(BuildContext context, WidgetRef ref, ThemeData theme) {
    return InkWell(
      onTap: () => _pickTime(context, ref),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.surfaceContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(Icons.schedule_rounded, size: 16, color: AppColors.secondary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                row.hasStartTime
                    ? 'Starts at ${formatMinuteOfDay(context, row.startTimeMinutes!)}'
                    : 'No start time set',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.secondary,
                ),
              ),
            ),
            if (row.hasStartTime)
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  Icons.close_rounded,
                  size: 16,
                  color: AppColors.secondary,
                ),
                tooltip: 'Clear start time',
                onPressed: () => ref
                    .read(programsRepositoryProvider)
                    .setScheduleStartTime(row.id, null),
              )
            else
              Icon(Icons.edit, size: 14, color: AppColors.secondary),
          ],
        ),
      ),
    );
  }

  Future<void> _pickTime(BuildContext context, WidgetRef ref) async {
    final current = row.startTimeMinutes;
    final initial = current == null
        ? const TimeOfDay(hour: 7, minute: 0)
        : TimeOfDay(hour: current ~/ 60, minute: current % 60);
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked == null) return;
    await ref
        .read(programsRepositoryProvider)
        .setScheduleStartTime(row.id, picked.hour * 60 + picked.minute);
  }

  Future<void> _start(BuildContext context, WidgetRef ref) async {
    final navigator = Navigator.of(context);
    final service = ref.read(scheduledWorkoutServiceProvider);
    try {
      await offerStartWorkoutAdaptation(context, ref, scheduleId: row.id);
      if (!context.mounted) return;
      await service.startScheduledWorkoutById(row.id);
      // Transition directly to the active workout screen on the Workouts tab.
      ref.read(mainTabIndexProvider.notifier).state = MainTab.train.index;
      if (context.mounted && navigator.canPop()) {
        navigator.pop();
      }
    } on StateError catch (error) {
      if (!context.mounted) return;
      AppNotice.show(
        context,
        error.message.toString(),
        kind: AppNoticeKind.error,
      );
    }
  }

  /// Status-gated: `done`/`in_progress` rows already have a real session
  /// (`completedSessionId` is set at start time, not completion) so they open
  /// the actual logged/live `WorkoutHistoryView` — never the stale plan.
  /// Every other status (`planned`, `moved`, `skipped`) still pushes the
  /// standalone preview route, so looking ahead in the calendar gets a real
  /// back-stack entry and never materializes a session, since the preview
  /// resolves its own plan read-only via `plannedWorkoutPreviewProvider`.
  Future<void> _viewWorkout(BuildContext context, WidgetRef ref) async {
    if (row.isDone || row.isInProgress) {
      final completedSessionId = row.completedSessionId;
      if (completedSessionId == null) {
        AppNotice.show(
          context,
          'This scheduled workout no longer exists.',
          kind: AppNoticeKind.info,
        );
        return;
      }
      Navigator.of(context).pop();
      if (!context.mounted) return;
      context.push(AppPaths.workoutHistory(completedSessionId));
      return;
    }
    Navigator.of(context).pop();
    if (!context.mounted) return;
    context.push(AppPaths.plannedWorkoutPreview(row.id));
  }

  Future<void> _assignTemplate(BuildContext context, WidgetRef ref) async {
    final picked = await TemplatePickerSheet.show(context);
    if (picked == null || !context.mounted) return;
    await _applyTemplate(context, ref, picked.id);
  }

  Future<void> _createTemplate(BuildContext context, WidgetRef ref) async {
    final created = await TemplateBuilderView.show(
      context,
      returnsSelection: true,
    );
    if (created == null || !context.mounted) return;
    await _applyTemplate(context, ref, created.id);
  }

  Future<void> _applyTemplate(
    BuildContext context,
    WidgetRef ref,
    int templateId,
  ) async {
    if (row.day == null || row.program == null) {
      await ref
          .read(programsRepositoryProvider)
          .setScheduleTemplateOverride(row.id, templateId);
      return;
    }
    await TemplateScopeSheet.apply(
      context,
      ref,
      scheduleId: row.id,
      programDayId: row.day!.id,
      programId: row.program!.id,
      date: row.date,
      dayTitle: row.title,
      templateId: templateId,
    );
  }

  Future<void> _unlink(BuildContext context, WidgetRef ref) async {
    final repo = ref.read(programsRepositoryProvider);
    if (row.hasTemplateOverride) {
      await repo.setScheduleTemplateOverride(row.id, null);
      return;
    }
    await repo.setProgramDayTemplate(row.day!.id, null);
    await repo.rematerializeProgram(row.program!.id);
  }

  Future<void> _move(BuildContext context, WidgetRef ref) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: row.date,
      firstDate: row.date.addDays(-180),
      lastDate: row.date.addDays(365),
    );
    if (picked == null) return;
    await ref
        .read(programsRepositoryProvider)
        .moveScheduledWorkout(scheduleId: row.id, newDate: picked);
    if (ref.read(calendarSyncEnabledProvider)) {
      final calService = ref.read(calendarServiceProvider);
      final calId = ref.read(selectedCalendarIdProvider);
      unawaited(calService.syncWorkoutNow(row.id, targetCalendarId: calId));
    }
  }
}

class _ActionChip extends StatelessWidget {
  const _ActionChip({
    required this.icon,
    required this.label,
    required this.onTap,
    this.destructive = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final color = destructive
        ? context.hxSwap(Colors.redAccent, (hx) => hx.danger)
        : AppColors.onSurfaceVariant;
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () {
        Haptics.light();
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.surfaceContainer,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: AppColors.outlineVariant.withValues(alpha: 0.4),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 6),
            Text(
              label,
              style: Theme.of(
                context,
              ).textTheme.labelMedium?.copyWith(color: color),
            ),
          ],
        ),
      ),
    );
  }
}
