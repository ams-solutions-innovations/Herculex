import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/notifications/in_app_notification_controller.dart';
import 'package:herculex/core/notifications/in_app_notification_model.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/components/hx_sheet.dart';
import 'package:herculex/design_system/components/premium_text_field.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/features/programs/application/programs_providers.dart';
import 'package:herculex/features/programs/data/programs_repository.dart';
import 'package:herculex/features/workout_report/presentation/report_context_sheet.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/features/workouts/domain/exercise_substitution.dart';
import 'package:herculex/features/workouts/presentation/dialogs/swap_scope_dialog.dart';
import 'package:herculex/features/workouts/presentation/widgets/exercise_artwork.dart';

class SmartSubstitutionSheet extends ConsumerStatefulWidget {
  final WorkoutExerciseData? workoutExercise;
  final ExerciseCatalogData originalExercise;

  const SmartSubstitutionSheet({
    super.key,
    this.workoutExercise,
    required this.originalExercise,
  });

  static void show(
    BuildContext context, {
    required WorkoutExerciseData workoutExercise,
    required ExerciseCatalogData originalExercise,
  }) {
    HxSheet.show(
      context,
      builder: (_) => SmartSubstitutionSheet(
        workoutExercise: workoutExercise,
        originalExercise: originalExercise,
      ),
    );
  }

  /// Opens the biomechanical substitution browser in picker mode (for workout
  /// templates / previews) and resolves to the chosen replacement exercise.
  static Future<ExerciseCatalogData?> pickSubstitute(
    BuildContext context, {
    required ExerciseCatalogData originalExercise,
  }) {
    return HxSheet.show<ExerciseCatalogData>(
      context,
      builder: (_) =>
          SmartSubstitutionSheet(originalExercise: originalExercise),
    );
  }

  @override
  ConsumerState<SmartSubstitutionSheet> createState() =>
      _SmartSubstitutionSheetState();
}

class _SmartSubstitutionSheetState
    extends ConsumerState<SmartSubstitutionSheet> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _selectedEquipment = 'All';

  final List<String> _equipmentFilters = [
    'All',
    'Barbell',
    'Dumbbell',
    'Cable',
    'Machine',
    'Bodyweight',
  ];

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      setState(() {
        _searchQuery = _searchController.text;
      });
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final catalogAsync = ref.watch(
      exerciseCatalogProvider(const ExerciseCatalogFilter()),
    );
    final recentHistoryAsync = ref.watch(recentExerciseIdsProvider);

    return HxSheet(
      title: widget.workoutExercise == null
          ? 'Substitute Exercise'
          : 'Smart Substitution',
      subtitle:
          'Replace ${widget.originalExercise.name} with a biomechanically similar exercise',
      scrollable: true,
      initialSize: 0.85,
      minSize: 0.5,
      maxSize: 0.95,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildOriginalExercise(theme),
          const SizedBox(height: 24),
          Text(
            "Filter Candidates",
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          PremiumTextField(
            controller: _searchController,
            hintText: "Search all exercises...",
            prefixIcon: Icons.search,
          ),
          const SizedBox(height: 12),
          _buildEquipmentFilterRow(),
          const SizedBox(height: 24),
          Text(
            _searchQuery.trim().isEmpty
                ? "Suggested Biomechanical Matches"
                : "Search Results (best matches first)",
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          catalogAsync.when(
            data: (catalog) {
              return recentHistoryAsync.when(
                data: (recentHistory) {
                  // Biomechanical matches first; when searching, any other
                  // catalog exercise matching the query is appended below.
                  var filtered = ExerciseSubstitution.searchSubstitutes(
                    original: widget.originalExercise,
                    candidates: catalog,
                    recentExerciseIds: recentHistory,
                    query: _searchQuery,
                  );

                  // Apply local interactive filters
                  if (_selectedEquipment != 'All') {
                    filtered = filtered
                        .where(
                          (m) =>
                              m.exercise.equipment.toLowerCase() ==
                              _selectedEquipment.toLowerCase(),
                        )
                        .toList();
                  }

                  if (filtered.isEmpty) {
                    return Container(
                      padding: const EdgeInsets.symmetric(vertical: 40),
                      alignment: Alignment.center,
                      child: Column(
                        children: [
                          Icon(
                            Icons.fitness_center_rounded,
                            size: 48,
                            color: AppColors.onSurfaceVariant.withValues(
                              alpha: 0.4,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            "No matching candidates found",
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: AppColors.secondary,
                            ),
                          ),
                        ],
                      ),
                    );
                  }

                  return ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (ctx, index) {
                      final match = filtered[index];
                      return _buildReplacementCard(match, theme);
                    },
                  );
                },
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, _) => Center(child: HxLoadError(err)),
              );
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (err, _) => Center(child: HxLoadError(err)),
          ),
          const SizedBox(height: 40),
        ],
      ),
    );
  }

  Widget _buildOriginalExercise(ThemeData theme) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: AppColors.primary.withValues(alpha: 0.25),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                "Original",
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.primary,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.2,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  widget.originalExercise.primaryMuscle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              ExerciseArtwork(exercise: widget.originalExercise, size: 56),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  widget.originalExercise.name,
                  style: theme.textTheme.displayMedium?.copyWith(
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _buildTag(widget.originalExercise.mechanics, theme),
              _buildTag(
                widget.originalExercise.force,
                theme,
                isHighlight: true,
              ),
              _buildTag(widget.originalExercise.plane, theme),
              _buildTag(widget.originalExercise.equipment, theme),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEquipmentFilterRow() {
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _equipmentFilters.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (ctx, index) {
          final filter = _equipmentFilters[index];
          final isSelected = _selectedEquipment == filter;
          return GestureDetector(
            onTap: () {
              setState(() {
                _selectedEquipment = filter;
              });
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: isSelected
                    ? AppColors.primary
                    : AppColors.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isSelected
                      ? AppColors.primary
                      : AppColors.outlineVariant.withValues(alpha: 0.5),
                ),
              ),
              child: Text(
                filter,
                style: TextStyle(
                  color: isSelected ? Colors.white : AppColors.onSurface,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  fontSize: 13,
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildReplacementCard(RankedSubstitution match, ThemeData theme) {
    final candidate = match.exercise;
    final bool isHighlyCompatible = match.percentage >= 80;

    return InkWell(
      onTap: () async {
        final workoutExercise = widget.workoutExercise;
        if (workoutExercise == null) {
          Navigator.of(context).pop(candidate);
          return;
        }
        final programsRepo = ref.read(programsRepositoryProvider);
        // Resolved before the swap: without a slot the program row is matched
        // on the exercise the session started with.
        final source = await programsRepo.programSourceForWorkoutExercise(
          workoutExercise.id,
        );
        if (!mounted) return;
        var permanently = false;
        ProgramExerciseReplacementScope? scope;
        // A freestyle workout has nothing to write back to, so it never asks.
        if (source != null) {
          final choice = await showDialog<SwapChoice>(
            context: context,
            builder: (ctx) => SwapScopeDialog(
              exerciseName: candidate.name,
              percentage: match.isBiomechanicalMatch ? match.percentage : null,
              // Any program-day row can be scoped by week; only
              // template-backed days fall back to "Permanently".
              hasWaves: source.programDayExerciseId != null,
            ),
          );
          if (choice == null) return;
          permanently = choice != SwapChoice.today;
          scope = switch (choice) {
            SwapChoice.thisWave => ProgramExerciseReplacementScope.thisWave,
            SwapChoice.futureWaves =>
              ProgramExerciseReplacementScope.thisAndFutureWaves,
            SwapChoice.entireBlock =>
              ProgramExerciseReplacementScope.entireBlock,
            _ => null,
          };
        }

        final changeReason = mounted
            ? await showReportReasonSheet(context)
            : null;
        if (!mounted) return;
        await ref
            .read(workoutsRepositoryProvider)
            .substituteExercise(
              workoutExerciseId: workoutExercise.id,
              newExerciseId: candidate.id,
              // Template-driven days are edited by the repository itself;
              // program days go through the scoped replacement below.
              permanently: permanently && source?.programDayExerciseId == null,
              reason: changeReason?.name,
            );
        final blueprintRowId = source?.programDayExerciseId;
        if (permanently && blueprintRowId != null) {
          await programsRepo.replaceProgramExerciseSlot(
            programDayExerciseId: blueprintRowId,
            replacementExerciseId: candidate.id,
            scope: scope ?? ProgramExerciseReplacementScope.entireBlock,
          );
          await programsRepo.rematerializeProgram(source!.programId);
        }
        // Force refresh recent history
        ref.invalidate(recentExerciseIdsProvider);
        if (mounted) {
          Navigator.pop(context);
          ref
              .read(inAppNotificationControllerProvider.notifier)
              .show(
                InAppNotificationItem.exerciseReplaced(
                  exerciseName: candidate.name,
                  permanently: permanently,
                ),
              );
        }
      },
      borderRadius: BorderRadius.circular(24),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: isHighlyCompatible
                ? AppColors.primary.withValues(alpha: 0.15)
                : AppColors.outlineVariant.withValues(alpha: 0.3),
            width: isHighlyCompatible ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          children: [
            ExerciseArtwork(exercise: candidate, size: 44, radius: 10),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          candidate.name,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (match.isHistoryMatch) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.blueAccent.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            "HISTORY",
                            style: TextStyle(
                              color: Colors.blueAccent,
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    "${candidate.primaryMuscle} • ${candidate.equipment}",
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.secondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _buildTag(candidate.mechanics, theme, fontSize: 10),
                      _buildTag(candidate.plane, theme, fontSize: 10),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            if (match.isBiomechanicalMatch)
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: isHighlyCompatible
                          ? AppColors.primary.withValues(alpha: 0.1)
                          : AppColors.outlineVariant.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      "${match.percentage}%",
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: isHighlyCompatible
                            ? AppColors.primary
                            : AppColors.secondary,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    "Match",
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.secondary,
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            const SizedBox(width: 4),
            Icon(
              Icons.chevron_right_rounded,
              color: AppColors.onSurfaceVariant.withValues(alpha: 0.7),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTag(
    String text,
    ThemeData theme, {
    bool isHighlight = false,
    double fontSize = 11,
  }) {
    if (text.isEmpty || text.toLowerCase() == 'none')
      return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: isHighlight
            ? AppColors.primary.withValues(alpha: 0.08)
            : AppColors.surfaceContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isHighlight
              ? AppColors.primary.withValues(alpha: 0.3)
              : AppColors.outlineVariant.withValues(alpha: 0.3),
        ),
      ),
      child: Text(
        text[0].toUpperCase() + text.substring(1),
        style: theme.textTheme.bodyMedium?.copyWith(
          fontSize: fontSize,
          color: isHighlight ? AppColors.primary : AppColors.secondary,
          fontWeight: isHighlight ? FontWeight.bold : FontWeight.normal,
        ),
      ),
    );
  }
}
