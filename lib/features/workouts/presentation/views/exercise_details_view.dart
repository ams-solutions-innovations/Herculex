import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/core/utils/units.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/components/hx_load_error.dart';
import 'package:herculex/design_system/components/hx_screen_shell.dart';
import 'package:herculex/features/analytics/application/analytics_providers.dart';
import 'package:herculex/features/workouts/application/exercise_progress_providers.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/features/workouts/domain/logging_metric.dart';
import 'package:herculex/features/workouts/presentation/sheets/exercise_history_transfer_sheet.dart';
import 'package:herculex/features/workouts/presentation/widgets/exercise_detail_chrome.dart';
import 'package:herculex/features/workouts/presentation/widgets/exercise_history_tab.dart';
import 'package:herculex/features/workouts/presentation/widgets/exercise_overview_tab.dart';
import 'package:herculex/features/workouts/presentation/widgets/exercise_progress_format.dart';
import 'package:herculex/features/workouts/presentation/widgets/exercise_setup_tab.dart';

class ExerciseDetailsView extends ConsumerWidget {
  final int exerciseId;

  const ExerciseDetailsView({super.key, required this.exerciseId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(
      exerciseCatalogProvider(const ExerciseCatalogFilter()),
    );

    return catalog.when(
      loading: () => const _DetailsLoading(),
      error: (error, _) => _DetailsMessage(child: HxLoadError(error)),
      data: (exercises) {
        final exercise = exercises
            .where((candidate) => candidate.id == exerciseId)
            .firstOrNull;
        if (exercise == null) {
          return const _DetailsMessage(child: Text('Exercise not found'));
        }
        return _ExerciseDetailsBody(exercise: exercise);
      },
    );
  }
}

class _ExerciseDetailsBody extends ConsumerStatefulWidget {
  const _ExerciseDetailsBody({required this.exercise});

  final ExerciseCatalogData exercise;

  @override
  ConsumerState<_ExerciseDetailsBody> createState() =>
      _ExerciseDetailsBodyState();
}

class _ExerciseDetailsBodyState extends ConsumerState<_ExerciseDetailsBody> {
  ExerciseDetailTab _tab = ExerciseDetailTab.overview;

  /// Primary muscles first, then the assisting ones.
  List<String> _muscles() {
    final rows =
        ref.watch(trainingSnapshotProvider).valueOrNull?.exerciseMuscles ??
        const <ExerciseMuscleData>[];
    final mine = rows.where((row) => row.exerciseId == widget.exercise.id);
    final names = <String>{
      for (final role in const ['primary', 'secondary'])
        for (final row in mine)
          if (row.role == role) row.muscle,
    };
    return names.isEmpty
        ? [widget.exercise.primaryMuscle]
        : names.take(3).toList();
  }

  @override
  Widget build(BuildContext context) {
    final exercise = widget.exercise;
    final metric = LoggingMetric.fromId(exercise.loggingMetric);
    final progressAsync = ref.watch(exerciseProgressProvider(exercise.id));
    final progress = progressAsync.valueOrNull;
    final format = progress == null
        ? null
        : ExerciseProgressFormat(
            weight: ref.watch(weightFormatProvider),
            distance: ref.watch(distanceFormatProvider),
            measure: progress.measure,
          );

    Widget withProgress(Widget Function() build) {
      if (progressAsync.hasError) return HxLoadError(progressAsync.error!);
      if (progress == null) {
        return const Padding(
          padding: EdgeInsets.all(32),
          child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
        );
      }
      return progress.isEmpty ? const ExerciseNoHistory() : build();
    }

    final tabs = ExerciseDetailTabs(
      selected: _tab,
      onSelected: (tab) => setState(() => _tab = tab),
    );

    return HxScreenShell(
      title: 'Exercise',
      padding: const EdgeInsets.symmetric(horizontal: 16),
      actions: [
        IconButton(
          tooltip: 'Transfer history',
          icon: const Icon(Icons.drive_file_move_outline),
          onPressed: () => ExerciseHistoryTransferSheet.show(context, exercise),
        ),
      ],
      children: [
        ExerciseDetailHeader(
          exercise: exercise,
          muscles: _muscles(),
          metric: metric,
          compact: _tab != ExerciseDetailTab.overview,
        ),
        const SizedBox(height: 16),
        if (_tab == ExerciseDetailTab.overview &&
            progress != null &&
            !progress.isEmpty) ...[
          ExerciseHeadlineTiles(
            progress: progress,
            format: format!,
            now: ref.watch(clockProvider).now(),
          ),
          const SizedBox(height: 16),
        ],
        tabs,
        const SizedBox(height: 16),
        switch (_tab) {
          ExerciseDetailTab.overview => withProgress(
            () => ExerciseOverviewTab(
              exercise: exercise,
              metric: metric,
              progress: progress!,
              format: format!,
            ),
          ),
          ExerciseDetailTab.history => withProgress(
            () => ExerciseHistoryTab(
              progress: progress!,
              format: format!,
              onOpenWorkout: (id) => context.push(AppPaths.workoutHistory(id)),
            ),
          ),
          ExerciseDetailTab.setup => ExerciseSetupTab(
            exercise: exercise,
            metric: metric,
          ),
        },
      ],
    );
  }
}

class _DetailsLoading extends StatelessWidget {
  const _DetailsLoading();

  @override
  Widget build(BuildContext context) =>
      const _DetailsMessage(child: CircularProgressIndicator());
}

class _DetailsMessage extends StatelessWidget {
  const _DetailsMessage({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.transparent,
    body: Center(child: child),
  );
}
