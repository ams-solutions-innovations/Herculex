import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/utils/clock_format.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/theme/haptics.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/programs/domain/schedule_status.dart';
import 'package:herculex/features/programs/domain/scheduled_workout_row.dart';
import 'package:herculex/features/programs/domain/session_completion.dart';
import 'package:herculex/features/workout_report/application/workout_report_providers.dart';
import 'package:herculex/features/workouts/presentation/widgets/workout_icon_badge.dart';

/// Colour of a session that was trained but not to the end.
Color partialSessionColor(BuildContext context) =>
    context.hxSwap(const Color(0xFFFFCC00), (hx) => hx.warning);

/// Colour for a scheduled session's status chip and calendar dot. [partial]
/// is the trained-but-incomplete shade of done.
Color scheduleStatusColor(
  BuildContext context,
  String status, {
  bool partial = false,
}) => switch (status) {
  ScheduleStatus.done when partial => partialSessionColor(context),
  ScheduleStatus.done => context.hxSwap(
    const Color(0xFF34C759),
    (hx) => hx.success,
  ),
  // Orange, but not the warning brown that a partial session takes.
  ScheduleStatus.inProgress => context.hxSwap(
    const Color(0xFFFF9F0A),
    (hx) => hx.domainTraining,
  ),
  ScheduleStatus.skipped => AppColors.outlineVariant,
  ScheduleStatus.moved => context.hxInk(const Color(0xFFAF52DE)),
  _ => AppColors.primary,
};

/// One scheduled session, as shown on the week board and in the day sheet.
///
/// The drag affordance is deliberately split: [dragIndex] wires the handle to
/// the enclosing `ReorderableListView` (reorder within a day), while dragging
/// the tile *body* long-press moves it to another day. Handle-vs-body keeps the
/// two gestures from competing.
class SessionTile extends ConsumerWidget {
  const SessionTile({
    super.key,
    required this.row,
    this.onTap,
    this.dragIndex,
    this.compact = false,
  });

  final ScheduledWorkoutRow row;
  final VoidCallback? onTap;

  /// Index within the enclosing reorderable list; null hides the handle.
  final int? dragIndex;

  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final completion = row.isDone
        ? (ref.watch(scheduleCompletionProvider).value?[row.id])
        : null;
    final color = scheduleStatusColor(
      context,
      row.status,
      partial: SessionCompletion.isPartial(completion),
    );
    final dimmed = row.isSkipped || row.isDone;

    return Opacity(
      opacity: dimmed ? 0.55 : 1,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap == null
              ? null
              : () {
                  Haptics.selection();
                  onTap!();
                },
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: 12,
              vertical: compact ? 8 : 12,
            ),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: AppColors.outlineVariant.withValues(alpha: 0.4),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 4,
                  height: compact ? 28 : 36,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 10),
                WorkoutIconBadge(
                  icon: row.icon,
                  size: compact ? 28 : 36,
                  fontSize: compact ? 15 : 18,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        row.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          decoration: row.isSkipped
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                      const SizedBox(height: 2),
                      _Subtitle(row: row, completion: completion),
                    ],
                  ),
                ),
                if (row.hasTemplateOverride && !row.schedule.isOwnWorkout)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Icon(
                      Icons.swap_horiz_rounded,
                      size: 16,
                      color: AppColors.secondary,
                    ),
                  ),
                if (dragIndex != null)
                  ReorderableDragStartListener(
                    index: dragIndex!,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: Icon(
                        Icons.drag_indicator,
                        size: 20,
                        color: AppColors.outlineVariant,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Subtitle extends StatelessWidget {
  const _Subtitle({required this.row, this.completion});

  final ScheduledWorkoutRow row;
  final double? completion;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodySmall?.copyWith(
      color: AppColors.secondary,
      fontSize: 11,
    );

    final parts = <String>[];
    if (row.hasStartTime) {
      parts.add(formatMinuteOfDay(context, row.startTimeMinutes!));
    }
    if (row.template != null) {
      // An own workout already has its template's name as the title.
      if (!row.schedule.isOwnWorkout) parts.add(row.template!.name);
    } else if (row.isEmpty) {
      parts.add('No exercises yet');
    }
    if (!row.isEmpty) {
      parts.add(
        row.exerciseCount == 1
            ? '1 exercise'
            : '${row.exerciseCount} exercises',
      );
    }
    if (row.status != ScheduleStatus.planned) parts.add(row.statusLabel);
    if (SessionCompletion.isPartial(completion)) {
      parts.add(SessionCompletion.label(completion!));
    }

    return Row(
      children: [
        if (row.isEmpty && row.template == null)
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Icon(
              Icons.error_outline_rounded,
              size: 12,
              color: AppColors.secondary,
            ),
          ),
        Flexible(
          child: Text(
            parts.join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ),
      ],
    );
  }
}
