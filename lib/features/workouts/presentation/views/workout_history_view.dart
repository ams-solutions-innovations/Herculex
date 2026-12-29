import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/core/storage/local_photo_store.dart';
import 'package:herculex/core/utils/clock_format.dart';
import 'package:herculex/core/utils/units.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/health/application/health_providers.dart';
import 'package:herculex/features/workout_import/domain/imported_workout.dart';
import 'package:herculex/features/workout_report/application/workout_report_providers.dart';
import 'package:herculex/features/workout_report/presentation/workout_report_card.dart';
import 'package:herculex/features/workout_scan/domain/scan_window.dart';
import 'package:herculex/features/workout_scan/presentation/workout_scan_view.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/features/workouts/domain/equipment_variants.dart';
import 'package:herculex/features/workouts/domain/logging_metric.dart';
import 'package:herculex/features/workouts/domain/workout_icon_generator.dart';
import 'package:herculex/features/workouts/presentation/dialogs/duration_picker_dialog.dart';
import 'package:herculex/features/workouts/presentation/dialogs/save_as_template_dialog.dart';
import 'package:herculex/features/workouts/presentation/past_workout_editor.dart';
import 'package:herculex/features/workouts/presentation/sheets/workout_icon_picker_sheet.dart';
import 'package:herculex/features/workouts/presentation/views/active_workout_view.dart';
import 'package:herculex/features/workouts/presentation/widgets/health_summary_card.dart';
import 'package:herculex/features/workouts/presentation/widgets/history_exercise_card.dart';
import 'package:herculex/features/workouts/presentation/widgets/history_summary.dart';
import 'package:herculex/features/workouts/presentation/widgets/workout_heart_card.dart';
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

  /// Fills a health summary from pasted text. The summary is replaced by a
  /// new session, so this page is replaced by that one.
  Future<void> _pasteText(
    BuildContext context,
    WorkoutSessionData entry,
    DateTime endedAt,
  ) async {
    final router = GoRouter.of(context);
    final id = await router.push<int>(
      AppRoutes.workoutScan,
      extra: WorkoutScanArgs(
        startWithText: true,
        window: ScanWindow(
          startedAt: entry.startedAt,
          endedAt: endedAt,
          caloriesKcal: entry.caloriesBurned,
          sessionId: entry.id,
        ),
      ),
    );
    if (id != null) {
      unawaited(router.pushReplacement(AppPaths.workoutHistory(id)));
    }
  }

  /// Fills a health summary with a template's sets and opens the editor.
  Future<void> _fromTemplate(
    BuildContext context,
    WidgetRef ref,
    WorkoutSessionData entry,
  ) async {
    final navigator = Navigator.of(context);
    final notices = AppNotice.of(context);
    final past = ref.read(pastWorkoutsRepositoryProvider);
    final template = await pickTemplateOfPastWorkout(context);
    if (template == null) return;
    try {
      await fillPastWorkoutFromTemplate(
        navigator: navigator,
        past: past,
        sessionId: entry.id,
        templateId: template.id,
      );
    } on Exception catch (e) {
      notices.show(
        'Could not use that template. ($e)',
        kind: AppNoticeKind.error,
      );
    }
  }

  void _edit(BuildContext context, WorkoutSessionData session) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          body: ActiveWorkoutView(session: session, isEditMode: true),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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

    final rows = exercises.valueOrNull ?? const <WorkoutExerciseData>[];
    // With nothing logged the page keeps the name in its header.
    final title = sessionIcon == null
        ? sessionTitle
        : '$sessionIcon $sessionTitle';

    return HxScreenShell(
      title: rows.isEmpty ? title : 'Workout',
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
            if (session != null) _edit(context, session);
          },
        ),
        IconButton(
          icon: Icon(
            Icons.delete_outline,
            color: context.hxSwap(Colors.redAccent, (hx) => hx.danger),
          ),
          tooltip: 'Delete Workout',
          onPressed: () async {
            final confirmed = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('Delete workout?'),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'This permanently deletes this workout and all logged '
                      'sets.',
                    ),
                    const SizedBox(height: HxSpace.x5),
                    HxDialogButton(
                      label: 'Delete',
                      icon: Icons.delete_outline_rounded,
                      tone: HxDialogTone.danger,
                      onPressed: () => Navigator.pop(ctx, true),
                    ),
                    const SizedBox(height: HxSpace.x3),
                    HxDialogButton(
                      label: 'Cancel',
                      tone: HxDialogTone.quiet,
                      onPressed: () => Navigator.pop(ctx, false),
                    ),
                  ],
                ),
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
        if (session != null && rows.isNotEmpty) ...[
          HistoryHero(
            title: sessionTitle,
            when:
                '${DateFormat('EEEE, MMM d, yyyy').format(session.startedAt)} · '
                '${formatClockTime(context, session.startedAt)}',
            icon: sessionIcon,
            onPickIcon: () => _pickIcon(context, ref, session, sessionIcon),
          ),
          const SizedBox(height: HxSpace.x4),
          _stats(context, ref, session),
          const SizedBox(height: HxSpace.x3),
          _actions(context, ref, session),
          if (_photoFile(session) case final photo?) ...[
            const SizedBox(height: HxSpace.x3),
            _photo(context, ref, session, photo),
          ],
          const SizedBox(height: HxSpace.x4),
        ],
        if (session?.endedAt != null && !(isHealthEntry && rows.isEmpty))
          Padding(
            padding: const EdgeInsets.only(bottom: HxSpace.x4),
            child: WorkoutReportCard(sessionId: sessionId),
          ),
        WorkoutHeartCard(
          sessionId: sessionId,
          padding: const EdgeInsets.only(bottom: HxSpace.x4),
        ),
        exercises.when(
          data: (rows) {
            if (rows.isEmpty) {
              if (isHealthEntry && session != null) {
                return HealthSummaryCard(
                  session: session,
                  onPickExercises: () => _edit(context, session),
                  onTemplate: () => _fromTemplate(context, ref, session),
                  onPasteText: switch (session.endedAt) {
                    // A summary with a photo is never replaced.
                    final end? when session.photoPath == null =>
                      () => _pasteText(context, session, end),
                    _ => null,
                  },
                );
              }
              return const Center(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: Text('No exercises recorded for this session.'),
                ),
              );
            }
            // HxScreenShell already supplies the page's scroll view. A
            // nested, expanded ListView receives unbounded height here and
            // consequently fails to paint completed exercises.
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [for (final we in rows) _exerciseCard(we, catalogById)],
            );
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: HxLoadError(e)),
        ),
      ],
    );
  }

  Widget _exerciseCard(
    WorkoutExerciseData row,
    Map<int, ExerciseCatalogData> catalog,
  ) {
    final exercise = catalog[row.exerciseId];
    return HistoryExerciseCard(
      workoutExercise: row,
      exercise: exercise,
      metric: exercise == null
          ? LoggingMetric.weightReps
          : effectiveLoggingMetric(
              exercise: exercise,
              equipmentVariant: row.equipmentVariant,
            ),
      isWeightedBodyweight:
          (row.equipmentVariant ?? exercise?.modality) == 'weighted',
    );
  }

  Widget _stats(
    BuildContext context,
    WidgetRef ref,
    WorkoutSessionData session,
  ) {
    final summary = ref.watch(sessionSummaryProvider(sessionId)).valueOrNull;
    final report = session.endedAt == null
        ? null
        : ref.watch(workoutReportProvider(sessionId)).valueOrNull;
    final duration = session.endedAt?.difference(session.startedAt);
    final tonnage = summary?.tonnageKg ?? 0;
    return HistoryStatGrid(
      duration: duration == null
          ? null
          : duration.inHours > 0
          ? '${duration.inHours}h ${duration.inMinutes.remainder(60)}m'
          : '${duration.inMinutes}m',
      setsDone: report?.completedSets ?? summary?.totalSets ?? 0,
      setsPlanned: report?.plannedSets ?? 0,
      volume: tonnage > 0
          ? ref.watch(weightFormatProvider).format(tonnage)
          : null,
      calories: session.caloriesBurned ?? summary?.caloriesBurned,
      onEditDuration: () => _editDuration(context, ref, session),
    );
  }

  Future<void> _editDuration(
    BuildContext context,
    WidgetRef ref,
    WorkoutSessionData session,
  ) async {
    final minutes =
        session.endedAt?.difference(session.startedAt).inMinutes ?? 45;
    final picked = await DurationPickerDialog.show(
      context,
      initialMinutes: minutes > 0 ? minutes : 45,
    );
    if (picked == null || picked <= 0) return;
    await ref
        .read(workoutsRepositoryProvider)
        .endSession(
          session.id,
          endedAt: session.startedAt.add(Duration(minutes: picked)),
        );
  }

  Future<void> _pickIcon(
    BuildContext context,
    WidgetRef ref,
    WorkoutSessionData session,
    String? current,
  ) async {
    if (current == null) return;
    final picked = await WorkoutIconPickerSheet.show(
      context,
      currentIcon: current,
      title: 'Workout Icon',
      subtitle: _titleFor(session),
    );
    if (picked != null) {
      await ref
          .read(workoutsRepositoryProvider)
          .updateSessionIcon(session.id, picked);
    }
  }

  File? _photoFile(WorkoutSessionData session) {
    final path = session.photoPath;
    if (path == null) return null;
    final file = LocalPhotoStore.resolveSync(path);
    return file.existsSync() ? file : null;
  }

  Widget _photo(
    BuildContext context,
    WidgetRef ref,
    WorkoutSessionData session,
    File file,
  ) {
    Widget button(IconData icon, Color colour, VoidCallback onPressed) =>
        CircleAvatar(
          radius: 16,
          // fixed-colour: sits on the photo
          backgroundColor: Colors.black54,
          child: IconButton(
            padding: EdgeInsets.zero,
            icon: Icon(icon, size: 16, color: colour),
            onPressed: onPressed,
          ),
        );
    return Stack(
      children: [
        ClipRRect(
          borderRadius: HxRadius.lgAll,
          child: Image.file(
            file,
            height: 160,
            width: double.infinity,
            fit: BoxFit.cover,
          ),
        ),
        Positioned(
          top: 8,
          right: 8,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              button(
                Icons.camera_alt_rounded,
                // fixed-colour: sits on the photo
                Colors.white,
                () => _pickPhoto(context, ref, session.id, ImageSource.camera),
              ),
              const SizedBox(width: 6),
              button(
                Icons.delete_outline_rounded,
                // fixed-colour: sits on the photo
                Colors.redAccent,
                () async {
                  await ref
                      .read(workoutsRepositoryProvider)
                      .updateSessionPhoto(session.id, null);
                  ref.invalidate(workoutSessionProvider(session.id));
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _actions(
    BuildContext context,
    WidgetRef ref,
    WorkoutSessionData session,
  ) {
    final style = OutlinedButton.styleFrom(
      foregroundColor: context.hx.onSurface,
      padding: const EdgeInsets.symmetric(horizontal: HxSpace.x2),
      textStyle: TextStyle(
        fontFamily: Theme.of(context).textTheme.titleMedium?.fontFamily,
        fontSize: 14,
        fontWeight: FontWeight.w700,
      ),
    );
    return IntrinsicHeight(
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              style: style,
              onPressed: () => saveWorkoutAsTemplate(
                context,
                ref,
                sessionId: session.id,
                suggestedName: _titleFor(session),
              ),
              icon: const Icon(Icons.bookmark_add_outlined, size: 18),
              label: const Text('Save as template'),
            ),
          ),
          if (_photoFile(session) == null) ...[
            const SizedBox(width: HxSpace.x3),
            Expanded(
              child: OutlinedButton.icon(
                style: style,
                onPressed: () =>
                    _pickPhoto(context, ref, session.id, ImageSource.gallery),
                icon: const Icon(Icons.add_a_photo_outlined, size: 18),
                label: const Text('Add photo'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// The session's own name, falling back to its date when unnamed.
  String _titleFor(WorkoutSessionData? session) {
    if (session == null) return 'Workout';
    final name = session.name?.trim() ?? '';
    if (name.isNotEmpty) return name;
    return DateFormat('EEE, MMM d').format(session.startedAt);
  }
}
