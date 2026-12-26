import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/design_system/components/app_bottom_sheet.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/components/hx_doodle.dart';
import 'package:herculex/design_system/components/hx_living_doodle.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/workout_import/application/health_import_providers.dart';
import 'package:herculex/features/workout_import/domain/health_workout.dart';
import 'package:herculex/features/workout_import/presentation/health_import_panel.dart';
import 'package:herculex/features/workout_scan/domain/scan_window.dart';
import 'package:herculex/features/workout_scan/presentation/workout_scan_view.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/features/workouts/presentation/past_workout_editor.dart';
import 'package:herculex/features/workouts/presentation/widgets/found_workout_choices.dart';

/// More than this and the card only counts the rest.
const _listed = 3;

/// Home: workouts done without Herculex in the last week. A single one asks
/// what it was; several can be added in one tap, or one by one by tapping it.
/// Takes no space when there are none.
class MissedWorkoutCard extends ConsumerWidget {
  const MissedWorkoutCard({
    super.key,
    this.padding = const EdgeInsets.only(bottom: HxSpace.x6),
  });

  /// Space around the card, only while it shows.
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workouts =
        ref.watch(missedHealthWorkoutsProvider).valueOrNull ?? const [];
    if (workouts.isEmpty) return const SizedBox.shrink();
    final source = ref.watch(healthImportSourceProvider);
    final theme = Theme.of(context);
    final single = workouts.length == 1;
    final tile = context.hxBlock(HxBlock.training);
    return Padding(
      padding: padding,
      child: HxTint(
        block: HxBlock.training,
        child: HxCard(
          accent: tile == null ? context.hx.primary : null,
          fill: tile,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      single
                          ? 'Workout found in ${source.label}'
                          : '${workouts.length} workouts found in '
                                '${source.label}',
                      style: theme.textTheme.labelLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Dismiss',
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: () => _dismiss(context, ref, workouts),
                  ),
                ],
              ),
              if (context.hxLook.showsDoodles)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: _details(context, ref, workouts),
                      ),
                    ),
                    const HxLivingDoodle(HxDoodleId.foundWorkout, size: 84),
                  ],
                )
              else
                ..._details(context, ref, workouts),
              const SizedBox(height: HxSpace.x2),
              if (single) _choices(context, ref, workouts.single),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: HxSpace.x2,
                children: [
                  TextButton(
                    onPressed: () => context.push(AppRoutes.workoutImport),
                    child: Text(
                      single
                          ? 'Older workouts from ${source.label}'
                          : 'See all',
                    ),
                  ),
                  if (!single)
                    FilledButton(
                      onPressed: () => _add(context, ref, workouts),
                      child: Text('Add all ${workouts.length}'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _choices(BuildContext context, WidgetRef ref, HealthWorkout workout) =>
      FoundWorkoutChoices(
        onTemplate: () => _fromTemplate(context, ref, workout),
        onPasteText: () => _pasteText(context, workout),
        onPickExercises: () => _add(context, ref, [workout], open: true),
        onKeep: () => _add(context, ref, [workout]),
      );

  /// The same choices for one of several.
  Future<void> _choose(
    BuildContext context,
    WidgetRef ref,
    HealthWorkout workout,
  ) => AppBottomSheet.show<void>(
    context,
    builder: (sheet) {
      VoidCallback then(VoidCallback act) => () {
        Navigator.pop(sheet);
        act();
      };
      return AppBottomSheet(
        title: workout.activity,
        subtitle: healthWorkoutSummary(context, workout.toImported()),
        scrollable: false,
        child: FoundWorkoutChoices(
          onTemplate: then(() => _fromTemplate(context, ref, workout)),
          onPasteText: then(() => _pasteText(context, workout)),
          onPickExercises: then(
            () => _add(context, ref, [workout], open: true),
          ),
          onKeep: then(() => _add(context, ref, [workout])),
        ),
      );
    },
  );

  /// What was found: the first few, then how many more.
  List<Widget> _details(
    BuildContext context,
    WidgetRef ref,
    List<HealthWorkout> workouts,
  ) {
    final theme = Theme.of(context);
    final single = workouts.length == 1;
    Widget figures(HealthWorkout workout) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(workout.activity, style: theme.textTheme.titleMedium),
        Text(
          healthWorkoutSummary(context, workout.toImported()),
          style: theme.textTheme.bodyMedium,
        ),
        if (single && workout.appName.isNotEmpty)
          Text(
            'Recorded by ${workout.appName}',
            style: theme.textTheme.bodySmall,
          ),
      ],
    );
    return [
      for (final workout in workouts.take(_listed)) ...[
        if (single)
          figures(workout)
        else
          InkWell(
            onTap: () => _choose(context, ref, workout),
            child: Row(
              children: [
                Expanded(child: figures(workout)),
                Icon(
                  Icons.chevron_right_rounded,
                  color: context.hx.onSurfaceVariant,
                ),
              ],
            ),
          ),
        const SizedBox(height: HxSpace.x2),
      ],
      if (workouts.length > _listed)
        Text(
          '+${workouts.length - _listed} more',
          style: theme.textTheme.bodySmall,
        ),
    ];
  }

  /// Fills the found workout from pasted text, then opens what was logged.
  Future<void> _pasteText(BuildContext context, HealthWorkout workout) async {
    // Taken now: the card is gone once the workout is logged.
    final router = GoRouter.of(context);
    final id = await router.push<int>(
      AppRoutes.workoutScan,
      extra: WorkoutScanArgs(
        startWithText: true,
        window: ScanWindow(
          startedAt: workout.start,
          endedAt: workout.end,
          caloriesKcal: workout.kcal,
          healthId: workout.id,
        ),
      ),
    );
    if (id != null) unawaited(router.push(AppPaths.workoutHistory(id)));
  }

  /// Adds the found workout with a template's sets, then opens the editor and
  /// after it the finished workout.
  Future<void> _fromTemplate(
    BuildContext context,
    WidgetRef ref,
    HealthWorkout workout,
  ) async {
    // Taken now: the card is gone once the workout is added.
    final notices = AppNotice.of(context);
    final router = GoRouter.of(context);
    final navigator = Navigator.of(context, rootNavigator: true);
    final importer = ref.read(healthWorkoutImporterProvider);
    final sessions = ref.read(workoutsRepositoryProvider);
    final past = ref.read(pastWorkoutsRepositoryProvider);
    final template = await pickTemplateOfPastWorkout(context);
    // Nothing is added until a template is picked.
    if (template == null) return;
    try {
      final entry = await importer.add([workout.toImported()]);
      final uuid = entry.sessionUuids.singleOrNull;
      final session = uuid == null ? null : await sessions.sessionByUuid(uuid);
      if (session == null) return;
      await fillPastWorkoutFromTemplate(
        navigator: navigator,
        past: past,
        sessionId: session.id,
        templateId: template.id,
      );
      unawaited(router.push(AppPaths.workoutHistory(session.id)));
    } on Exception catch (e) {
      notices.show(
        'Could not use that template. ($e)',
        kind: AppNoticeKind.error,
      );
    }
    if (context.mounted) ref.invalidate(missedHealthWorkoutsProvider);
  }

  Future<void> _add(
    BuildContext context,
    WidgetRef ref,
    List<HealthWorkout> workouts, {
    bool open = false,
  }) async {
    final notices = AppNotice.of(context);
    // Both are taken now: the card is gone once the workout is added.
    final router = open ? GoRouter.of(context) : null;
    final sessions = ref.read(workoutsRepositoryProvider);
    try {
      final entry = await ref.read(healthWorkoutImporterProvider).add([
        for (final w in workouts) w.toImported(),
      ]);
      if (entry.workouts > 0) {
        final added = entry.workouts == 1
            ? '1 workout added.'
            : '${entry.workouts} workouts added.';
        notices.show('$added Undo in Profile → Import workouts.');
      }
      if (router != null && entry.sessionUuids.length == 1) {
        final added = await sessions.sessionByUuid(entry.sessionUuids.single);
        if (added != null) {
          unawaited(router.push(AppPaths.workoutHistory(added.id)));
        }
      }
    } on Exception catch (e) {
      notices.show(
        'Could not add the workouts. ($e)',
        kind: AppNoticeKind.error,
      );
    }
    if (context.mounted) ref.invalidate(missedHealthWorkoutsProvider);
  }

  Future<void> _dismiss(
    BuildContext context,
    WidgetRef ref,
    List<HealthWorkout> workouts,
  ) async {
    await ref.read(handledHealthWorkoutsStoreProvider).add([
      for (final w in workouts) w.id,
    ]);
    if (context.mounted) ref.invalidate(missedHealthWorkoutsProvider);
  }
}
