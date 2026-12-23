import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/design_system/components/hx_back_button.dart';
import 'package:herculex/design_system/components/hx_screen_shell.dart';
import 'package:herculex/design_system/components/premium_button.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/features/dashboard/application/dashboard_providers.dart';
import 'package:herculex/features/programs/application/programs_providers.dart';
import 'package:herculex/features/programs/domain/schedule_status.dart';
import 'package:herculex/features/programs/domain/slot_prescription.dart'
    as slot_prescription;
import 'package:herculex/features/programs/presentation/sheets/template_scope_sheet.dart';
import 'package:herculex/features/programs/presentation/sheets/start_workout_adaptation.dart';
import 'package:herculex/features/shell/main_scaffold.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/features/workouts/data/planned_session_resolver.dart';
import 'package:herculex/features/workouts/domain/set_type.dart';
import 'package:herculex/features/workouts/domain/workout_icon_generator.dart';
import 'package:herculex/features/workouts/presentation/views/template_builder_view.dart';
import 'package:herculex/features/workouts/presentation/widgets/exercise_artwork.dart';
import 'package:herculex/features/workouts/presentation/widgets/workout_icon_badge.dart';

/// A standalone pushed route (FLOW-02, D-09) rendering a scheduled workout's
/// full plan from a `scheduleId` alone, via [plannedWorkoutPreviewProvider].
/// Replaces the sheet-on-sheet `_WorkoutPlanPreviewSheet` that used to live
/// inside `DayDetailSheet`, so the preview has a real back-stack entry.
///
/// Viewing this screen never creates a `WorkoutSessions` row — the Start
/// workout CTA is the only action that does, mirroring
/// `DayDetailSheet._start`'s pop-then-navigate pattern.
class PlannedWorkoutPreviewView extends ConsumerStatefulWidget {
  const PlannedWorkoutPreviewView({super.key, required this.scheduleId});

  final int scheduleId;

  @override
  ConsumerState<PlannedWorkoutPreviewView> createState() =>
      _PlannedWorkoutPreviewViewState();
}

class _PlannedWorkoutPreviewViewState
    extends ConsumerState<PlannedWorkoutPreviewView> {
  late int _scheduleId = widget.scheduleId;
  bool _isApplyingEdit = false;

  @override
  void didUpdateWidget(covariant PlannedWorkoutPreviewView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scheduleId != widget.scheduleId) {
      _scheduleId = widget.scheduleId;
    }
  }

  Future<void> _edit(PlannedWorkoutPreviewData data) async {
    final scheduleId = _scheduleId;
    final programId = data.scheduled.schedule.programId;
    final programDay = data.scheduled.programDay;
    final dateIso = data.scheduled.schedule.dateIso;
    final occurrenceIndex = data.scheduled.schedule.occurrenceIndex;

    final templates = ref.read(templatesRepositoryProvider);
    final copy = await templates.createFromPlannedSession(
      data.plan,
      name: data.scheduled.title,
    );
    if (!mounted) return;
    final saved = await TemplateBuilderView.show(
      context,
      existing: copy,
      returnsSelection: true,
    );
    if (saved == null || !mounted) {
      // Backed out of the editor: don't leave an unused copy behind.
      await templates.deleteTemplate(copy.id);
      return;
    }

    var targetScheduleId = scheduleId;
    setState(() => _isApplyingEdit = true);
    try {
      if (programId == null || programDay == null) {
        await ref
            .read(programsRepositoryProvider)
            .setScheduleTemplateOverride(scheduleId, saved.id);
      } else {
        final applied = await TemplateScopeSheet.apply(
          context,
          ref,
          scheduleId: scheduleId,
          programDayId: programDay.id,
          programId: programId,
          date: DateTime.parse(dateIso),
          dayTitle: data.scheduled.title,
          templateId: saved.id,
        );
        if (!applied) {
          await templates.deleteTemplate(saved.id);
        } else {
          // "Every wave" rematerializes future ScheduledWorkouts rows with
          // new primary keys; rebind to the replacement row before clearing
          // _isApplyingEdit so the preview never flashes "no longer exists".
          final rebound = await ref
              .read(programsRepositoryProvider)
              .findScheduledWorkoutId(
                programDayId: programDay.id,
                dateIso: dateIso,
                occurrenceIndex: occurrenceIndex,
              );
          if (rebound != null) {
            targetScheduleId = rebound;
          }
        }
      }
    } finally {
      if (mounted) {
        setState(() {
          _scheduleId = targetScheduleId;
          _isApplyingEdit = false;
        });
        ref.invalidate(plannedWorkoutPreviewProvider(_scheduleId));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final dataAsync = ref.watch(plannedWorkoutPreviewProvider(_scheduleId));

    final data = dataAsync.valueOrNull;
    final canEdit =
        !_isApplyingEdit &&
        data != null &&
        (data.status == ScheduleStatus.planned ||
            data.status == ScheduleStatus.moved);
    const loading = Padding(
      padding: EdgeInsets.all(32),
      child: Center(child: CircularProgressIndicator()),
    );
    const missing = Padding(
      padding: EdgeInsets.all(32),
      child: Center(child: Text('This scheduled workout no longer exists.')),
    );
    return HxScreenShell(
      title: 'Planned workout',
      actions: [
        if (canEdit)
          HxCircleButton(
            icon: Icons.edit_outlined,
            tooltip: 'Edit',
            onTap: () => _edit(data),
          ),
      ],
      children: [
        if (_isApplyingEdit)
          data == null
              ? loading
              : _PlanBody(data: data, scheduleId: _scheduleId)
        else
          dataAsync.when(
            data: (data) => data == null
                ? missing
                : _PlanBody(data: data, scheduleId: _scheduleId),
            loading: () => loading,
            error: (_, _) => missing,
          ),
      ],
    );
  }
}

class _PlanBody extends StatelessWidget {
  const _PlanBody({required this.data, required this.scheduleId});

  final PlannedWorkoutPreviewData data;
  final int scheduleId;

  bool get _showStartCta =>
      data.plan.exercises.isNotEmpty &&
      (data.status == ScheduleStatus.planned ||
          data.status == ScheduleStatus.moved);

  Future<void> _start(BuildContext context, WidgetRef ref) async {
    try {
      await offerStartWorkoutAdaptation(context, ref, scheduleId: scheduleId);
      if (!context.mounted) return;
      await ref
          .read(scheduledWorkoutServiceProvider)
          .startScheduledWorkoutById(scheduleId);
      ref.read(mainTabIndexProvider.notifier).state = MainTab.train.index;
      if (context.mounted) {
        if (Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
        } else {
          context.go(AppRoutes.app);
        }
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final plan = data.plan;
    final sessionIcon =
        WorkoutIconGenerator.normalizeIcon(plan.icon) ?? data.scheduled.icon;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            WorkoutIconBadge(icon: sessionIcon, size: 36, fontSize: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '${plan.name} · ${plan.exercises.length} exercises',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.secondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        if (data.adaptationReason != null) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(Icons.tune_rounded, color: AppColors.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Adapted for this week: ${data.adaptationReason}',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        for (final (index, plannedExercise) in plan.exercises.indexed) ...[
          Builder(
            builder: (context) {
              final exercise = data.exercises[plannedExercise.exerciseId];
              return Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: AppColors.outlineVariant.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 24,
                      height: 24,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '${index + 1}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    if (exercise != null)
                      ExerciseArtwork(
                        exercise: exercise,
                        size: 44,
                        radius: 10,
                        equipmentVariant: plannedExercise.equipmentVariant,
                      )
                    else
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: AppColors.surfaceVariant,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          Icons.fitness_center_rounded,
                          size: 20,
                          color: AppColors.primary,
                        ),
                      ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            exercise?.name ?? 'Exercise',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            formatPlannedExerciseSets(plannedExercise),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.secondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          if (index != plan.exercises.length - 1) const SizedBox(height: 8),
        ],
        if (plan.exercises.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: Text(
              'No exercises are planned yet.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppColors.secondary,
              ),
            ),
          ),
        if (_showStartCta)
          Consumer(
            builder: (context, ref, _) =>
                ref.watch(platformCapabilitiesProvider).hasLiveWorkout
                ? Padding(
                    padding: const EdgeInsets.only(top: 24),
                    child: Center(
                      child: PremiumButton(
                        text: 'Start workout',
                        icon: Icons.play_arrow_rounded,
                        onTap: () => _start(context, ref),
                      ),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
      ],
    );
  }
}

/// Formats [exercise]'s sets into the same segment-string convention as
/// `SlotPrescription.format()` — consecutive sets sharing identical reps,
/// set type, intent, %1RM and warmup status are grouped into one run (e.g.
/// `"2x8 @40% + 3x8 @70%"`), so the preview shows real set-by-set detail
/// rather than a single compact summary line.
///
/// Public (not `_`-prefixed) so it can be unit-tested directly; used only by
/// [_PlanBody] in this file otherwise.
@visibleForTesting
String formatPlannedExerciseSets(PlannedExerciseSnapshot exercise) {
  if (exercise.sets.isEmpty) return 'No sets prescribed';
  final runs = <List<PlannedSetSnapshot>>[];
  for (final set in exercise.sets) {
    final currentRun = runs.isEmpty ? null : runs.last;
    if (currentRun != null && _sameSetRun(currentRun.last, set)) {
      currentRun.add(set);
    } else {
      runs.add([set]);
    }
  }
  final segments = runs.map(_formatSetRun).join(' + ');
  return '$segments · Rest ${exercise.restSeconds}s';
}

bool _sameSetRun(PlannedSetSnapshot a, PlannedSetSnapshot b) {
  return a.repsMin == b.repsMin &&
      a.repsMax == b.repsMax &&
      a.setType == b.setType &&
      a.intent == b.intent &&
      a.percentOf1Rm == b.percentOf1Rm &&
      a.isWarmup == b.isWarmup;
}

String _formatSetRun(List<PlannedSetSnapshot> run) {
  final first = run.first;
  final count = run.length;
  final intent = slot_prescription.Intent.fromId(first.intent);
  final reps = intent == slot_prescription.Intent.amrap
      ? (first.repsMin != null ? '${first.repsMin}+ AMRAP' : 'AMRAP')
      : first.repsMin == first.repsMax
      ? '${first.repsMin ?? '—'}'
      : '${first.repsMin ?? '—'}-${first.repsMax ?? '—'}';
  final buffer = StringBuffer('${count}x$reps');

  if (first.percentOf1Rm != null) {
    buffer.write(' @${(first.percentOf1Rm! * 100).round()}%');
  } else {
    if (intent != slot_prescription.Intent.amrap &&
        intent != slot_prescription.Intent.toFailure) {
      buffer.write(' @RIR${intent.rir}');
    }
  }

  final setType = SetType.fromId(first.setType);
  if (setType != SetType.standard) {
    buffer.write(' ${setType.label}');
  }

  final formatted = buffer.toString();
  return first.isWarmup ? 'Warmup: $formatted' : formatted;
}
