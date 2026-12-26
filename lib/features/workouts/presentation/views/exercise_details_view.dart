import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/core/utils/units.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/components/hx_load_error.dart';
import 'package:herculex/design_system/components/hx_screen_shell.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/analytics/application/analytics_providers.dart';
import 'package:herculex/features/workouts/application/exercise_progress_providers.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/features/workouts/domain/equipment_variants.dart';
import 'package:herculex/features/workouts/domain/logging_metric.dart';
import 'package:herculex/features/workouts/presentation/sheets/exercise_history_transfer_sheet.dart';
import 'package:herculex/features/workouts/presentation/widgets/exercise_detail_chrome.dart';
import 'package:herculex/features/workouts/presentation/widgets/exercise_headline_tiles.dart';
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
  int _tabDirection = 1;
  String? _selectedVariant;
  String? _selectedAccessory;

  void _selectTab(ExerciseDetailTab tab) {
    if (tab == _tab) return;
    setState(() {
      _tabDirection = tab.index > _tab.index ? 1 : -1;
      _tab = tab;
    });
  }

  void _selectVariant(String? variant) {
    if (variant == _selectedVariant) return;
    setState(() => _selectedVariant = variant);
  }

  void _selectAccessory(String? accessory) {
    if (accessory == _selectedAccessory) return;
    setState(() => _selectedAccessory = accessory);
  }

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
    final allProgressAsync = ref.watch(exerciseProgressProvider(exercise.id));
    final allProgress = allProgressAsync.valueOrNull;
    final allVariants = allProgress?.variants ?? const [];
    final activeVariant =
        _selectedVariant != null &&
            allVariants.any((v) => v.variant == _selectedVariant)
        ? _selectedVariant
        : null;
    final variantProgressAsync = activeVariant == null
        ? allProgressAsync
        : ref.watch(
            exerciseProgressForVariantProvider((
              exerciseId: exercise.id,
              variant: activeVariant,
              accessoryCombo: null,
            )),
          );
    final allAccessories =
        variantProgressAsync.valueOrNull?.accessoryCombos ?? const <String>[];
    final activeAccessory =
        _selectedAccessory != null &&
            allAccessories.contains(_selectedAccessory)
        ? _selectedAccessory
        : null;
    final progressAsync = activeAccessory == null
        ? variantProgressAsync
        : ref.watch(
            exerciseProgressForVariantProvider((
              exerciseId: exercise.id,
              variant: activeVariant,
              accessoryCombo: activeAccessory,
            )),
          );
    final progress = progressAsync.valueOrNull;
    final format = progress == null
        ? null
        : ExerciseProgressFormat(
            weight: ref.watch(weightFormatProvider),
            distance: ref.watch(distanceFormatProvider),
            measure: progress.measure,
          );
    final reduceMotion = HxMotion.isReduced(context);
    final animDuration = reduceMotion ? Duration.zero : HxMotion.base;

    Widget withProgress(Widget Function() build) {
      if (progressAsync.hasError) return HxLoadError(progressAsync.error!);
      if (progress == null) {
        return const Padding(
          padding: EdgeInsets.all(32),
          child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
        );
      }
      if (!progress.isEmpty) return build();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ExerciseNoHistory(),
          if (progress.isLoadScored && _tab == ExerciseDetailTab.overview) ...[
            const SizedBox(height: 12),
            OwnOneRepMaxButton(exercise: exercise, format: format!),
          ],
        ],
      );
    }

    final tabs = ExerciseDetailTabs(selected: _tab, onSelected: _selectTab);
    final tabContent = switch (_tab) {
      ExerciseDetailTab.overview => withProgress(
        () => ExerciseOverviewTab(
          exercise: exercise,
          metric: metric,
          progress: progress!,
          format: format!,
          allVariants: allVariants,
          selectedVariant: activeVariant,
          onSelectVariant: _selectVariant,
          selectedAccessory: activeAccessory,
          onSelectAccessory: _selectAccessory,
        ),
      ),
      ExerciseDetailTab.history => withProgress(
        () => ExerciseHistoryTab(
          progress: progress!,
          format: format!,
          showVariant: allVariants.length > 1,
          onOpenWorkout: (id) => context.push(AppPaths.workoutHistory(id)),
        ),
      ),
      ExerciseDetailTab.setup => ExerciseSetupTab(
        exercise: exercise,
        metric: metric,
      ),
    };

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
        ),
        const SizedBox(height: 16),
        tabs,
        if (allVariants.length > 1 && _tab != ExerciseDetailTab.setup) ...[
          const SizedBox(height: 12),
          ExerciseVariantFilterBar(
            variants: [for (final v in allVariants) v.variant],
            selected: activeVariant,
            onSelected: _selectVariant,
            labelOf: equipmentVariantLabel,
          ),
        ],
        if (allAccessories.length > 1 && _tab != ExerciseDetailTab.setup) ...[
          const SizedBox(height: 8),
          ExerciseVariantFilterBar(
            variants: allAccessories,
            selected: activeAccessory,
            onSelected: _selectAccessory,
            labelOf: (combo) => combo,
            allLabel: 'All gear',
          ),
        ],
        const SizedBox(height: 16),
        AnimatedSize(
          duration: animDuration,
          curve: HxMotion.emphasized,
          alignment: Alignment.topCenter,
          child: AnimatedSwitcher(
            duration: animDuration,
            switchInCurve: HxMotion.emphasized,
            switchOutCurve: Curves.easeInCubic,
            layoutBuilder: (currentChild, previousChildren) => Stack(
              alignment: Alignment.topCenter,
              children: [...previousChildren, ?currentChild],
            ),
            transitionBuilder: (child, animation) {
              final isIncoming =
                  child.key == ValueKey((_tab, activeVariant, activeAccessory));
              final offset = isIncoming
                  ? Offset(_tabDirection * 0.04, 0)
                  : Offset(-_tabDirection * 0.04, 0);
              return FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: offset,
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              );
            },
            child: KeyedSubtree(
              key: ValueKey((_tab, activeVariant, activeAccessory)),
              child: tabContent,
            ),
          ),
        ),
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
