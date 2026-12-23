import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/dashboard/application/dashboard_providers.dart';
import 'package:herculex/features/dashboard/presentation/widgets/dashboard_shared.dart';
import 'package:herculex/features/gyms/presentation/gym_picker_sheet.dart';
import 'package:herculex/features/programs/presentation/sheets/start_workout_adaptation.dart';
import 'package:herculex/features/shell/main_scaffold.dart';
import 'package:herculex/features/workouts/presentation/widgets/workout_icon_badge.dart';
import 'package:intl/intl.dart';

/// Smart workout launcher (§18): reads the day's scheduled workout or the
/// nearest upcoming workout, and offers to start it pre-populated.
/// Shows when the next workout is planned (e.g. "Today", "Tuesday, Oct 27").
class SmartWorkoutLauncherCard extends ConsumerWidget {
  const SmartWorkoutLauncherCard({super.key});

  static String _formatDateBadge(String dateIso, DateTime today) {
    final todayIso =
        '${today.year.toString().padLeft(4, '0')}-'
        '${today.month.toString().padLeft(2, '0')}-'
        '${today.day.toString().padLeft(2, '0')}';
    if (dateIso == todayIso) {
      return 'Today';
    }
    final scheduledDate = DateTime.tryParse(dateIso);
    if (scheduledDate == null) return dateIso;

    final todayMidnight = DateTime(today.year, today.month, today.day);
    final schedMidnight = DateTime(
      scheduledDate.year,
      scheduledDate.month,
      scheduledDate.day,
    );
    final diffDays = todayMidnight.calendarDaysUntil(schedMidnight);

    if (diffDays == 1) {
      return 'Tomorrow, ${DateFormat('MMM d').format(scheduledDate)}';
    } else if (diffDays > 1 && diffDays < 7) {
      return '${DateFormat('EEEE').format(scheduledDate)}, ${DateFormat('MMM d').format(scheduledDate)}';
    } else {
      return DateFormat('EEE, MMM d').format(scheduledDate);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final today = ref.watch(localDayProvider);
    final nextWorkout = ref.watch(nextScheduledWorkoutProvider);

    return nextWorkout.when(
      data: (workout) {
        if (workout == null) {
          return dashboardCard(
            accent: context.hx.domainTraining,
            block: HxBlock.training,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                dashboardTitle(
                  context,
                  "Next Workout",
                  doodle: HxDoodleId.coffee,
                ),
                const SizedBox(height: 12),
                Text(
                  'No upcoming workouts scheduled.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AppColors.secondary,
                  ),
                ),
              ],
            ),
          );
        }

        final todayIso =
            '${today.year.toString().padLeft(4, '0')}-'
            '${today.month.toString().padLeft(2, '0')}-'
            '${today.day.toString().padLeft(2, '0')}';
        final isToday = workout.schedule.dateIso == todayIso;
        final dateBadgeText = _formatDateBadge(workout.schedule.dateIso, today);
        // The drawing is taller than the icon; keep the card within a stack.
        final gap = SizedBox(
          height: context.hxLook.tintedCards ? HxSpace.x1 : 12,
        );
        final titleText = isToday ? "Today's Plan" : "Next Workout";

        return dashboardCard(
          accent: context.hx.domainTraining,
          block: HxBlock.training,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: dashboardTitle(
                      context,
                      titleText,
                      doodle: HxDoodleId.squatDay,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: isToday
                          ? context.hx.domainTraining.withValues(alpha: 0.15)
                          : AppColors.surfaceContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      dateBadgeText,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: isToday
                            ? context.hxSwap(
                                context.hx.domainTraining,
                                (hx) => hx.onSurface,
                              )
                            : AppColors.secondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              gap,
              if (workout.isDone)
                Row(
                  children: [
                    Icon(
                      Icons.check_circle,
                      color: context.hxSwap(Colors.green, (hx) => hx.success),
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${workout.icon} ${workout.title} complete',
                        style: theme.textTheme.titleSmall,
                      ),
                    ),
                  ],
                )
              else ...[
                Row(
                  children: [
                    WorkoutIconBadge(
                      icon: workout.icon,
                      size: 40,
                      fontSize: 20,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            workout.title,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            '${workout.exerciseCount} exercises planned',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.secondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                gap,
                Row(
                  children: [
                    OutlinedButton.icon(
                      icon: const Icon(Icons.visibility_outlined, size: 18),
                      label: const Text('View'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: HxSpace.x4,
                        ),
                        side: context.hxTrack == null
                            ? null
                            : BorderSide(color: context.hxTrack!),
                      ),
                      onPressed: () => context.push(
                        AppPaths.plannedWorkoutPreview(workout.schedule.id),
                      ),
                    ),
                    // Starting a session is a phone job; the web only previews it.
                    if (ref
                        .watch(platformCapabilitiesProvider)
                        .hasLiveWorkout) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton.icon(
                          icon: const Icon(Icons.play_arrow),
                          label: Text(
                            workout.isInProgress
                                ? 'Resume workout'
                                : 'Start ${workout.title}?',
                            overflow: TextOverflow.ellipsis,
                          ),
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: HxSpace.x4,
                            ),
                          ),
                          onPressed: () async {
                            if (!isToday) {
                              final confirm = await showDialog<bool>(
                                context: context,
                                builder: (ctx) => AlertDialog(
                                  title: const Text('Start workout early?'),
                                  content: Text(
                                    'This workout is scheduled for $dateBadgeText. Do you want to start it today?',
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.pop(ctx, false),
                                      child: const Text('Cancel'),
                                    ),
                                    FilledButton(
                                      onPressed: () => Navigator.pop(ctx, true),
                                      child: const Text('Start now'),
                                    ),
                                  ],
                                ),
                              );
                              if (confirm != true) return;
                              if (!context.mounted) return;
                            }

                            final gym = await GymPickerSheet.resolve(
                              context,
                              ref,
                            );
                            if (gym.cancelled) {
                              return;
                            }
                            if (!context.mounted) {
                              return;
                            }
                            if (!workout.isStarted) {
                              await offerStartWorkoutAdaptation(
                                context,
                                ref,
                                scheduleId: workout.schedule.id,
                              );
                            }
                            if (!context.mounted) {
                              return;
                            }
                            try {
                              await ref
                                  .read(scheduledWorkoutServiceProvider)
                                  .startScheduledWorkout(
                                    workout,
                                    gymId: gym.gymId,
                                  );
                            } on StateError catch (error) {
                              if (context.mounted) {
                                AppNotice.show(
                                  context,
                                  error.message.toString(),
                                  kind: AppNoticeKind.error,
                                );
                              }
                              return;
                            }
                            ref.invalidate(nextScheduledWorkoutProvider);
                            ref.invalidate(todaysScheduledWorkoutProvider);
                            ref.read(mainTabIndexProvider.notifier).state =
                                MainTab.train.index;
                          },
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ],
          ),
        );
      },
      loading: () => dashboardCard(
        accent: context.hx.domainTraining,
        block: HxBlock.training,
        child: const Center(
          child: Padding(
            padding: EdgeInsets.all(16.0),
            child: CircularProgressIndicator(),
          ),
        ),
      ),
      error: (e, _) => dashboardCard(
        accent: context.hx.domainTraining,
        block: HxBlock.training,
        child: HxLoadError(e),
      ),
    );
  }
}
