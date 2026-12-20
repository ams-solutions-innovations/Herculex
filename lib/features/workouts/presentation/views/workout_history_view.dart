import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/core/storage/local_photo_store.dart';
import 'package:herculex/core/utils/clock_format.dart';
import 'package:herculex/core/utils/units.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/features/health/application/health_providers.dart';
import 'package:herculex/features/workout_import/domain/imported_workout.dart';
import 'package:herculex/features/workout_report/presentation/workout_report_card.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/features/workouts/domain/equipment_variants.dart';
import 'package:herculex/features/workouts/domain/logging_metric.dart';
import 'package:herculex/features/workouts/domain/set_metric_format.dart';
import 'package:herculex/features/workouts/domain/workout_icon_generator.dart';
import 'package:herculex/features/workouts/presentation/dialogs/duration_picker_dialog.dart';
import 'package:herculex/features/workouts/presentation/dialogs/save_as_template_dialog.dart';
import 'package:herculex/features/workouts/presentation/sheets/workout_icon_picker_sheet.dart';
import 'package:herculex/features/workouts/presentation/views/active_workout_view.dart';
import 'package:herculex/features/workouts/presentation/widgets/exercise_artwork.dart';
import 'package:herculex/features/workouts/presentation/widgets/health_summary_card.dart';
import 'package:herculex/services/ai/pending_ai_scan_service.dart';
import 'package:herculex/services/platform/image_pick_guard.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

class WorkoutHistoryView extends ConsumerWidget {
  final int sessionId;
  const WorkoutHistoryView({super.key, required this.sessionId});

  Future<void> _pickPhoto(
    BuildContext context,
    WidgetRef ref,
    int sessionId,
    ImageSource source,
  ) async {
    final notices = AppNotice.of(context);
    await ref
        .read(pendingAiScanServiceProvider)
        .setPendingContext(
          PendingAiScanContext(
            type: AiScanContextType.workoutPhoto,
            extra: {'sessionId': sessionId},
          ),
        );
    final picker = ImagePicker();
    final image = await pickOrExplain(
      notices,
      () => picker.pickImage(
        source: source,
        maxWidth: 1200,
        maxHeight: 1200,
        imageQuality: 85,
      ),
    );
    await ref.read(pendingAiScanServiceProvider).clearPendingContext();
    if (image == null) return;
    try {
      final relativePath = await LocalPhotoStore.savePickedPhoto(
        File(image.path),
        folder: LocalPhotoStore.workoutPhotosFolder,
      );
      await ref
          .read(workoutsRepositoryProvider)
          .updateSessionPhoto(sessionId, relativePath);
      ref.invalidate(workoutSessionProvider(sessionId));
      ref.invalidate(sessionSummaryProvider(sessionId));
    } catch (_) {
      if (context.mounted) {
        AppNotice.show(
          context,
          'Could not save workout photo. Please try another image.',
          kind: AppNoticeKind.error,
        );
      }
    }
  }

  Future<void> _syncToHealth(
    BuildContext context,
    WidgetRef ref,
    WorkoutSessionData session,
  ) async {
    final end = session.endedAt ?? DateTime.now();
    final health = ref.read(healthServiceProvider);
    final summary = await ref.read(sessionSummaryProvider(session.id).future);
    final kcal = summary.caloriesBurned;
    final success = await health.writeWorkoutToHealth(
      workoutSessionId: session.id,
      activityName: _titleFor(session),
      startTime: session.startedAt,
      endTime: end,
      totalCaloriesBurned: kcal,
    );

    if (context.mounted) {
      AppNotice.show(
        context,
        success
            ? 'Workout "${_titleFor(session)}" ($kcal kcal) sent to Health Connect / Samsung Health!'
            : 'Sync failed. Please check Health Connect permissions in settings.',
        kind: success ? AppNoticeKind.success : AppNoticeKind.error,
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final exercises = ref.watch(sessionExercisesProvider(sessionId));
    final catalog = ref.watch(
      exerciseCatalogProvider(const ExerciseCatalogFilter()),
    );
    final sessionAsync = ref.watch(workoutSessionProvider(sessionId));
    final session = sessionAsync.asData?.value;
    final catalogById = {
      for (final e in catalog.asData?.value ?? const <ExerciseCatalogData>[])
        e.id: e,
    };
    final sessionCatalogs = [
      for (final we in exercises.asData?.value ?? const <WorkoutExerciseData>[])
        ?catalogById[we.exerciseId],
    ];
    final sessionTitle = _titleFor(session);
    // Came from the phone's health store: sending it back would put a second
    // copy there, and with no sets there is nothing to report on.
    final isHealthEntry = importSourceOf(session?.notes)?.isHealth ?? false;
    final sessionIcon = session == null
        ? null
        : WorkoutIconGenerator.resolveSessionIcon(
            storedIcon: session.icon,
            sessionName: sessionTitle,
            exercises: sessionCatalogs,
          );

    return HxScreenShell(
      title: sessionIcon == null ? sessionTitle : '$sessionIcon $sessionTitle',
      actions: [
        if (!isHealthEntry)
          IconButton(
            icon: const Icon(Icons.sync_rounded),
            tooltip: 'Sync with Health Connect',
            onPressed: () {
              final session = sessionAsync.asData?.value;
              if (session != null) _syncToHealth(context, ref, session);
            },
          ),
        IconButton(
          icon: const Icon(Icons.edit),
          tooltip: 'Edit Workout',
          onPressed: () {
            final session = sessionAsync.valueOrNull;
            if (session == null) return;
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => Scaffold(
                  body: ActiveWorkoutView(session: session, isEditMode: true),
                ),
              ),
            );
          },
        ),
        IconButton(
          icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
          tooltip: 'Delete Workout',
          onPressed: () async {
            final confirmed = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('Delete workout?'),
                content: const Text(
                  'This permanently deletes this workout and all logged sets.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Cancel'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text(
                      'Delete',
                      style: TextStyle(color: Colors.redAccent),
                    ),
                  ),
                ],
              ),
            );
            if (confirmed == true && context.mounted) {
              await ref
                  .read(workoutsRepositoryProvider)
                  .deleteSession(sessionId);
              if (context.mounted) {
                Navigator.of(context).pop();
              }
            }
          },
        ),
      ],
      children: [
        if (sessionAsync.valueOrNull?.endedAt != null && !isHealthEntry)
          Padding(
            padding: const EdgeInsets.all(16),
            child: WorkoutReportCard(sessionId: sessionId),
          ),
        exercises.when(
          data: (rows) {
            if (rows.isEmpty) {
              final entry = sessionAsync.valueOrNull;
              if (isHealthEntry && entry != null) {
                return HealthSummaryCard(session: entry);
              }
              return const Center(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: Text('No exercises recorded for this session.'),
                ),
              );
            }
            final session = sessionAsync.asData?.value;
            final duration = session?.endedAt != null
                ? session!.endedAt!.difference(session.startedAt)
                : null;
            final durationStr = duration == null
                ? ''
                : duration.inHours > 0
                ? '${duration.inHours}h ${duration.inMinutes.remainder(60)}m'
                : '${duration.inMinutes}m';

            final calories =
                session?.caloriesBurned ??
                ref
                    .watch(sessionSummaryProvider(sessionId))
                    .valueOrNull
                    ?.caloriesBurned;

            final photo = session?.photoPath;
            final photoFile = photo == null
                ? null
                : LocalPhotoStore.resolveSync(photo);
            final hasPhoto = photoFile != null && photoFile.existsSync();

            return Column(
              children: [
                if (session != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${DateFormat('EEEE, MMM d, yyyy').format(session.startedAt)} · '
                          '${formatClockTime(context, session.startedAt)}',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: AppColors.secondary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (sessionIcon != null)
                              InkWell(
                                borderRadius: BorderRadius.circular(8),
                                onTap: () async {
                                  final picked =
                                      await WorkoutIconPickerSheet.show(
                                        context,
                                        currentIcon: sessionIcon,
                                        title: 'Workout Icon',
                                        subtitle: sessionTitle,
                                      );
                                  if (picked != null) {
                                    await ref
                                        .read(workoutsRepositoryProvider)
                                        .updateSessionIcon(session.id, picked);
                                  }
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.primary.withValues(
                                      alpha: 0.1,
                                    ),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: AppColors.outlineVariant
                                          .withValues(alpha: 0.4),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        sessionIcon,
                                        style: const TextStyle(fontSize: 14),
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        'Icon',
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              color: AppColors.primary,
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            HxPill(
                              onTap: () => saveWorkoutAsTemplate(
                                context,
                                ref,
                                sessionId: session.id,
                                suggestedName: sessionTitle,
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.bookmark_add_outlined,
                                    size: 14,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Save as template',
                                    style: theme.textTheme.labelSmall,
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.primary.withValues(
                                  alpha: 0.12,
                                ),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.local_fire_department_rounded,
                                    size: 13,
                                    color: AppColors.primary,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    calories == null
                                        ? '… kcal'
                                        : '≈$calories kcal',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: AppColors.primary,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            InkWell(
                              onTap: () async {
                                final currentDur =
                                    session.endedAt?.difference(
                                      session.startedAt,
                                    ) ??
                                    const Duration(minutes: 45);
                                final newMins = await DurationPickerDialog.show(
                                  context,
                                  initialMinutes: currentDur.inMinutes > 0
                                      ? currentDur.inMinutes
                                      : 45,
                                );
                                if (newMins != null && newMins > 0) {
                                  final newEndedAt = session.startedAt.add(
                                    Duration(minutes: newMins),
                                  );
                                  await ref
                                      .read(workoutsRepositoryProvider)
                                      .endSession(
                                        session.id,
                                        endedAt: newEndedAt,
                                      );
                                }
                              },
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceContainer,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: AppColors.outlineVariant.withValues(
                                      alpha: 0.3,
                                    ),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.timer_outlined,
                                      size: 13,
                                      color: AppColors.primary,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      durationStr.isNotEmpty
                                          ? durationStr
                                          : 'Set duration',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: AppColors.primary,
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                    const SizedBox(width: 4),
                                    Icon(
                                      Icons.edit_outlined,
                                      size: 11,
                                      color: AppColors.primary,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (!hasPhoto)
                              InkWell(
                                onTap: () => _pickPhoto(
                                  context,
                                  ref,
                                  session.id,
                                  ImageSource.gallery,
                                ),
                                borderRadius: BorderRadius.circular(8),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.surfaceContainer,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: AppColors.outlineVariant
                                          .withValues(alpha: 0.3),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.add_a_photo_outlined,
                                        size: 13,
                                        color: AppColors.secondary,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        'Add photo',
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: AppColors.secondary,
                                              fontSize: 11,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                        if (hasPhoto) ...[
                          const SizedBox(height: 10),
                          Stack(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: Image.file(
                                  photoFile,
                                  height: 130,
                                  width: double.infinity,
                                  fit: BoxFit.cover,
                                ),
                              ),
                              Positioned(
                                top: 6,
                                right: 6,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    CircleAvatar(
                                      radius: 14,
                                      backgroundColor: Colors.black54,
                                      child: IconButton(
                                        padding: EdgeInsets.zero,
                                        icon: const Icon(
                                          Icons.camera_alt_rounded,
                                          size: 14,
                                          color: Colors.white,
                                        ),
                                        onPressed: () => _pickPhoto(
                                          context,
                                          ref,
                                          session.id,
                                          ImageSource.camera,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    CircleAvatar(
                                      radius: 14,
                                      backgroundColor: Colors.black54,
                                      child: IconButton(
                                        padding: EdgeInsets.zero,
                                        icon: const Icon(
                                          Icons.delete_outline_rounded,
                                          size: 14,
                                          color: Colors.redAccent,
                                        ),
                                        onPressed: () async {
                                          await ref
                                              .read(workoutsRepositoryProvider)
                                              .updateSessionPhoto(
                                                session.id,
                                                null,
                                              );
                                          ref.invalidate(
                                            workoutSessionProvider(session.id),
                                          );
                                        },
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                // HxScreenShell already supplies the page's scroll view. A
                // nested, expanded ListView receives unbounded height here
                // and consequently fails to paint completed exercises.
                for (final we in rows) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Builder(
                      builder: (context) {
                        final exercise = catalog.asData?.value.firstWhere(
                          (e) => e.id == we.exerciseId,
                          orElse: () => _placeholder(we.exerciseId),
                        );
                        final isWeightedBw =
                            (we.equipmentVariant ?? exercise?.modality) ==
                            'weighted';
                        return _ExerciseBlock(
                          workoutExercise: we,
                          exercise: exercise,
                          exerciseName: exercise?.name ?? '',
                          metric: exercise != null
                              ? effectiveLoggingMetric(
                                  exercise: exercise,
                                  equipmentVariant: we.equipmentVariant,
                                )
                              : LoggingMetric.weightReps,
                          isWeightedBodyweight: isWeightedBw,
                        );
                      },
                    ),
                  ),
                ],
                const SizedBox(height: 24),
              ],
            );
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: HxLoadError(e)),
        ),
      ],
    );
  }

  /// The session's own name, falling back to its date when unnamed.
  String _titleFor(WorkoutSessionData? session) {
    if (session == null) return 'Workout';
    final name = session.name?.trim() ?? '';
    if (name.isNotEmpty) return name;
    return DateFormat('EEE, MMM d').format(session.startedAt);
  }

  ExerciseCatalogData _placeholder(int id) => ExerciseCatalogData(
    id: id,
    name: 'Unknown',
    primaryMuscle: '',
    equipment: '',
    mechanics: '',
    force: '',
    plane: '',
    defaultRestSeconds: 120,
    isCustom: false,
    category: 'strength',
    modality: 'barbell',
    cnsScore: 3,
    recoveryImpact: 3,
    loggingMetric: 'weight_reps',
    supportsWeightedBodyweight: false,
    isReviewed: false,
  );
}

class _ExerciseBlock extends ConsumerWidget {
  final WorkoutExerciseData workoutExercise;
  final ExerciseCatalogData? exercise;
  final String exerciseName;

  /// What this exercise is measured in — a logged plank reads as `2:00` here,
  /// not as `0 kg × 0` (EXR-05).
  final LoggingMetric metric;
  final bool isWeightedBodyweight;

  const _ExerciseBlock({
    required this.workoutExercise,
    this.exercise,
    required this.exerciseName,
    required this.metric,
    this.isWeightedBodyweight = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final setsAsync = ref.watch(
      setsForWorkoutExerciseProvider(workoutExercise.id),
    );

    return setsAsync.when(
      data: (rows) {
        final completedSets = rows.where((r) => r.isCompleted).toList();
        if (completedSets.isEmpty) {
          return const SizedBox.shrink();
        }

        return Container(
          margin: const EdgeInsets.symmetric(vertical: 8),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: AppColors.outlineVariant.withValues(alpha: 0.3),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (exercise != null)
                    ExerciseArtwork(
                      exercise: exercise!,
                      size: 42,
                      radius: 10,
                      equipmentVariant: workoutExercise.equipmentVariant,
                    )
                  else
                    Container(
                      width: 42,
                      height: 42,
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
                          exerciseName,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        if (exercise != null &&
                            exercise!.primaryMuscle.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            exercise!.primaryMuscle.toUpperCase(),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: AppColors.secondary,
                              fontWeight: FontWeight.w600,
                              fontSize: 10,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Column(
                children: [
                  for (var i = 0; i < completedSets.length; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 28,
                            child: Text(
                              completedSets[i].isWarmup ? 'W' : '${i + 1}',
                              style: theme.textTheme.titleSmall?.copyWith(
                                color: completedSets[i].isWarmup
                                    ? AppColors.secondary
                                    : null,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            SetMetricFormat.summariseSet(
                              completedSets[i],
                              metric: metric,
                              weight: ref.watch(weightFormatProvider),
                              distance: ref.watch(distanceFormatProvider),
                              isWeightedBodyweight: isWeightedBodyweight,
                            ),
                            style: theme.textTheme.bodyMedium,
                          ),
                          if (completedSets[i].rpeX10 != null) ...[
                            const SizedBox(width: 12),
                            Text(
                              '@${(completedSets[i].rpeX10! / 10).toStringAsFixed(1)}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: AppColors.primary,
                              ),
                            ),
                          ],
                          if (completedSets[i].completedAt != null) ...[
                            const Spacer(),
                            Text(
                              formatClockTime(
                                context,
                                completedSets[i].completedAt!,
                              ),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: AppColors.secondary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ),
        );
      },
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
    );
  }
}
