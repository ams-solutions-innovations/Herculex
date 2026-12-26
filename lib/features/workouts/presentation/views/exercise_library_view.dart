import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/programs/application/programs_providers.dart';
import 'package:herculex/features/programs/domain/programming_models.dart';
import 'package:herculex/features/workout_import/presentation/exercise_duplicates_sheet.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/features/workouts/data/workouts_repository.dart';
import 'package:herculex/features/workouts/presentation/sheets/exercise_affinity_sheet.dart';
import 'package:herculex/features/workouts/presentation/views/custom_exercise_builder_view.dart';
import 'package:herculex/features/workouts/presentation/widgets/exercise_artwork.dart';

const _muscleFilterOptions = <String>[
  'All',
  'Chest',
  'Back',
  'Shoulders',
  'Biceps',
  'Triceps',
  'Legs',
  'Quads',
  'Hamstrings',
  'Glutes',
  'Calves',
  'Core',
  'Abs',
  'Forearms',
];

const _movementFilterOptions = <String>[
  'Compound',
  'Isolation',
  'Push',
  'Pull',
  'Cardio',
  'Calisthenics',
];

@immutable
class _ExerciseLibraryFilterState {
  const _ExerciseLibraryFilterState({
    this.onlyFrequent = false,
    this.onlyCustom = false,
    this.category,
  });

  final bool onlyFrequent;
  final bool onlyCustom;
  final String? category;

  bool get hasActiveFilters => onlyFrequent || onlyCustom || category != null;

  String get activeLabel {
    final parts = <String>[
      if (onlyFrequent) 'Most Frequent',
      if (onlyCustom) 'Custom',
      ?category,
    ];
    return parts.isEmpty ? 'Filters' : parts.join(' · ');
  }

  _ExerciseLibraryFilterState copyWith({
    bool? onlyFrequent,
    bool? onlyCustom,
    String? category,
    bool clearCategory = false,
  }) {
    return _ExerciseLibraryFilterState(
      onlyFrequent: onlyFrequent ?? this.onlyFrequent,
      onlyCustom: onlyCustom ?? this.onlyCustom,
      category: clearCategory ? null : (category ?? this.category),
    );
  }
}

List<ExerciseCatalogData> _filterAndSortExercises({
  required List<ExerciseCatalogData> list,
  required _ExerciseLibraryFilterState filters,
  required String query,
  required Map<int, int> usageCounts,
  required ExerciseCatalogSnapshot? snapshot,
}) {
  var filtered = [...list];
  if (filters.onlyCustom) {
    filtered = filtered.where((e) => e.isCustom).toList();
  }
  if (filters.onlyFrequent) {
    filtered = filtered.where((e) => (usageCounts[e.id] ?? 0) > 0).toList();
  }

  if (query.isEmpty) {
    final isMuscle = ExerciseCatalogSnapshot.isMuscleCategory(filters.category);
    filtered.sort((a, b) {
      if (filters.onlyFrequent) {
        final countA = usageCounts[a.id] ?? 0;
        final countB = usageCounts[b.id] ?? 0;
        if (countA != countB) {
          return countB.compareTo(countA);
        }
      }
      if (isMuscle && snapshot != null) {
        final byFocus = snapshot
            .muscleFocusRank(a, filters.category)
            .compareTo(snapshot.muscleFocusRank(b, filters.category));
        if (byFocus != 0) return byFocus;
      }
      final countA = usageCounts[a.id] ?? 0;
      final countB = usageCounts[b.id] ?? 0;
      if (countA != countB) {
        return countB.compareTo(countA);
      }
      final tierA = _exercisePopularityTier(a);
      final tierB = _exercisePopularityTier(b);
      if (tierA != tierB) {
        return tierA.compareTo(tierB);
      }
      return a.name.compareTo(b.name);
    });
  }

  return filtered;
}

class ExerciseLibraryView extends ConsumerStatefulWidget {
  const ExerciseLibraryView({super.key});

  @override
  ConsumerState<ExerciseLibraryView> createState() =>
      _ExerciseLibraryViewState();
}

class _ExerciseLibraryViewState extends ConsumerState<ExerciseLibraryView> {
  final _searchCtrl = TextEditingController();
  String _query = '';
  var _filters = const _ExerciseLibraryFilterState();
  Timer? _debounce;

  static const _debounceDelay = Duration(milliseconds: 180);

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.removeListener(_onSearchChanged);
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    _debounce?.cancel();
    final text = _searchCtrl.text.trim();
    if (text.isEmpty) {
      setState(() => _query = '');
      return;
    }
    _debounce = Timer(_debounceDelay, () {
      if (mounted) setState(() => _query = text);
    });
  }

  Future<void> _openFilterSheet() async {
    final result = await _ExerciseLibraryFilterSheet.show(
      context,
      initialFilters: _filters,
      query: _query,
    );
    if (result != null && mounted) {
      setState(() => _filters = result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;

    final exercisesAsync = ref.watch(
      exerciseSearchProvider(
        ExerciseCatalogFilter(query: _query, category: _filters.category),
      ),
    );

    final snapshot = ref.watch(exerciseCatalogSnapshotProvider).asData?.value;
    final usageCounts =
        ref.watch(exerciseUsageCountsProvider).asData?.value ??
        const <int, int>{};

    final filteredList = exercisesAsync.whenData(
      (list) => _filterAndSortExercises(
        list: list,
        filters: _filters,
        query: _query,
        usageCounts: usageCounts,
        snapshot: snapshot,
      ),
    );

    return HxScreenShell(
      title: 'Exercise Library',
      titleIcon: Icons.fitness_center,
      showBack: ModalRoute.of(context)?.canPop ?? false,
      maxContentWidth: HxBreakpoints.wideMax,
      actions: [
        IconButton(
          tooltip: 'Add Custom Exercise',
          icon: Icon(Icons.add_rounded, color: hx.primary),
          onPressed: () async {
            final created = await CustomExerciseBuilderView.show(context);
            if (created != null && context.mounted) {
              context.push(AppPaths.exercise(created.id));
            }
          },
        ),
      ],
      slivers: [
        SliverToBoxAdapter(
          child: _buildHeaderControls(
            context,
            filteredList.asData?.value.length,
          ),
        ),
        ...filteredList.when(
          loading: () => const [
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: CircularProgressIndicator()),
              ),
            ),
          ],
          error: (err, _) => [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 32),
                child: Center(child: Text('Failed to load exercises: $err')),
              ),
            ),
          ],
          data: (filtered) => _buildResults(context, filtered, usageCounts),
        ),
      ],
    );
  }

  /// Full-width search bar and the count + bottom-sheet filter trigger row.
  Widget _buildHeaderControls(BuildContext context, int? resultCount) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final hasFilters = _filters.hasActiveFilters;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _searchCtrl,
          decoration: InputDecoration(
            hintText: 'Search exercises by name, muscle, equipment…',
            prefixIcon: const Icon(Icons.search_rounded, size: 20),
            suffixIcon: _searchCtrl.text.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.clear_rounded, size: 18),
                    onPressed: () {
                      _searchCtrl.clear();
                      setState(() => _query = '');
                    },
                  )
                : null,
            filled: true,
            fillColor: hx.surfaceVariant,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(20),
              borderSide: BorderSide.none,
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 12,
            ),
          ),
        ),
        if (_query.isEmpty) const ExerciseDuplicatesRow(),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Text(
                resultCount == null
                    ? ''
                    : '$resultCount ${resultCount == 1 ? 'exercise' : 'exercises'}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: hx.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (hasFilters) ...[
              IconButton(
                tooltip: 'Clear filters',
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                icon: Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: hx.onSurfaceVariant,
                ),
                onPressed: () => setState(
                  () => _filters = const _ExerciseLibraryFilterState(),
                ),
              ),
              const SizedBox(width: 4),
            ],
            Flexible(
              flex: 0,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 230),
                child: HxPill(
                  onTap: _openFilterSheet,
                  selected: hasFilters,
                  padding: const EdgeInsets.symmetric(
                    horizontal: HxSpace.x3,
                    vertical: HxSpace.x2 - 1,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.tune_rounded,
                        size: 16,
                        color: hasFilters ? hx.primary : hx.secondary,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          _filters.activeLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: hasFilters ? hx.primary : hx.secondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 2),
                      Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 16,
                        color: hasFilters ? hx.primary : hx.secondary,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  /// The exercises list: one lazy column on a phone, a lazy grid of two or
  /// three columns in a wide window.
  List<Widget> _buildResults(
    BuildContext context,
    List<ExerciseCatalogData> filtered,
    Map<int, int> usageCounts,
  ) {
    final theme = Theme.of(context);
    final hx = context.hx;

    if (filtered.isEmpty) {
      final (emptyTitle, emptyBody) = _emptyCopy();
      return [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 48),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _filters.onlyFrequent
                        ? Icons.history_rounded
                        : Icons.fitness_center_rounded,
                    size: 48,
                    color: hx.onSurfaceVariant.withValues(alpha: 0.4),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    emptyTitle,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: hx.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    emptyBody,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: hx.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  if (_filters.hasActiveFilters) ...[
                    const SizedBox(height: 16),
                    TextButton(
                      onPressed: () => setState(
                        () => _filters = const _ExerciseLibraryFilterState(),
                      ),
                      child: const Text('Clear filters'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ];
    }

    Widget tile(int index) {
      final exercise = filtered[index];
      final count = usageCounts[exercise.id] ?? 0;
      return _ExerciseLibraryTile(
        exercise: exercise,
        usageCount: _filters.onlyFrequent ? count : null,
        onTap: () => context.push(AppPaths.exercise(exercise.id)),
      );
    }

    return [
      SliverLayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.crossAxisExtent;
          if (width < HxBreakpoints.twoColumns) {
            return SliverList.separated(
              itemCount: filtered.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (_, index) => tile(index),
            );
          }
          return SliverGrid(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: HxMasonry.columnsFor(width),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              // Two-line names are the tallest a tile gets.
              mainAxisExtent: 112,
            ),
            delegate: SliverChildBuilderDelegate(
              (_, index) => tile(index),
              childCount: filtered.length,
            ),
          );
        },
      ),
    ];
  }

  (String, String) _emptyCopy() {
    if (_filters.onlyFrequent &&
        !_filters.onlyCustom &&
        _filters.category == null &&
        _query.isEmpty) {
      return (
        'No frequent exercises yet',
        'Complete a workout to see your most frequently logged exercises here.',
      );
    }
    if (_filters.onlyCustom &&
        !_filters.onlyFrequent &&
        _filters.category == null &&
        _query.isEmpty) {
      return (
        'No custom exercises yet',
        'Tap the + button to create your own custom exercise.',
      );
    }
    return (
      'No exercises found',
      'Try adjusting your search query or filters.',
    );
  }
}

class _ExerciseLibraryFilterSheet extends ConsumerStatefulWidget {
  const _ExerciseLibraryFilterSheet({
    required this.initialFilters,
    required this.query,
  });

  final _ExerciseLibraryFilterState initialFilters;
  final String query;

  static Future<_ExerciseLibraryFilterState?> show(
    BuildContext context, {
    required _ExerciseLibraryFilterState initialFilters,
    required String query,
  }) {
    return HxSheet.show<_ExerciseLibraryFilterState>(
      context,
      builder: (_) => _ExerciseLibraryFilterSheet(
        initialFilters: initialFilters,
        query: query,
      ),
    );
  }

  @override
  ConsumerState<_ExerciseLibraryFilterSheet> createState() =>
      _ExerciseLibraryFilterSheetState();
}

class _ExerciseLibraryFilterSheetState
    extends ConsumerState<_ExerciseLibraryFilterSheet> {
  late _ExerciseLibraryFilterState _draft;

  @override
  void initState() {
    super.initState();
    _draft = widget.initialFilters;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;

    final exercisesAsync = ref.watch(
      exerciseSearchProvider(
        ExerciseCatalogFilter(query: widget.query, category: _draft.category),
      ),
    );
    final snapshot = ref.watch(exerciseCatalogSnapshotProvider).asData?.value;
    final usageCounts =
        ref.watch(exerciseUsageCountsProvider).asData?.value ??
        const <int, int>{};

    final previewCount = exercisesAsync
        .whenData(
          (list) => _filterAndSortExercises(
            list: list,
            filters: _draft,
            query: widget.query,
            usageCounts: usageCounts,
            snapshot: snapshot,
          ).length,
        )
        .asData
        ?.value;

    return HxSheet(
      title: 'Filter Exercises',
      initialSize: 0.72,
      minSize: 0.45,
      maxSize: 0.92,
      trailing: _draft.hasActiveFilters
          ? TextButton(
              onPressed: () =>
                  setState(() => _draft = const _ExerciseLibraryFilterState()),
              child: const Text('Reset'),
            )
          : null,
      pinnedBottom: SizedBox(
        width: double.infinity,
        child: FilledButton(
          onPressed: () => Navigator.of(context).pop(_draft),
          style: FilledButton.styleFrom(
            backgroundColor: hx.primary,
            foregroundColor: hx.onPrimary,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          child: Text(
            previewCount == null
                ? 'Apply Filters'
                : 'Show $previewCount ${previewCount == 1 ? 'exercise' : 'exercises'}',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionLabel(theme, hx, 'QUICK FILTERS'),
          const SizedBox(height: HxSpace.x2),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _SheetFilterPill(
                label: 'Most Frequent',
                icon: Icons.trending_up_rounded,
                selected: _draft.onlyFrequent,
                onTap: () => setState(
                  () => _draft = _draft.copyWith(
                    onlyFrequent: !_draft.onlyFrequent,
                  ),
                ),
              ),
              _SheetFilterPill(
                label: 'Custom',
                icon: Icons.person_outline_rounded,
                selected: _draft.onlyCustom,
                onTap: () => setState(
                  () =>
                      _draft = _draft.copyWith(onlyCustom: !_draft.onlyCustom),
                ),
              ),
            ],
          ),
          const SizedBox(height: HxSpace.x5),
          _sectionLabel(theme, hx, 'MUSCLE GROUP'),
          const SizedBox(height: HxSpace.x2),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final muscle in _muscleFilterOptions)
                _SheetFilterPill(
                  label: muscle,
                  selected:
                      (muscle == 'All' && _draft.category == null) ||
                      _draft.category == muscle,
                  onTap: () => _toggleCategory(muscle),
                ),
            ],
          ),
          const SizedBox(height: HxSpace.x5),
          _sectionLabel(theme, hx, 'MOVEMENT & STYLE'),
          const SizedBox(height: HxSpace.x2),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final movement in _movementFilterOptions)
                _SheetFilterPill(
                  label: movement,
                  selected: _draft.category == movement,
                  onTap: () => _toggleCategory(movement),
                ),
            ],
          ),
          const SizedBox(height: HxSpace.x2),
        ],
      ),
    );
  }

  void _toggleCategory(String value) {
    setState(() {
      if (value == 'All' || _draft.category == value) {
        _draft = _draft.copyWith(clearCategory: true);
      } else {
        _draft = _draft.copyWith(category: value);
      }
    });
  }

  Widget _sectionLabel(ThemeData theme, HxColors hx, String text) {
    return Text(
      text,
      style: theme.textTheme.labelSmall?.copyWith(
        color: hx.onSurfaceVariant,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.8,
      ),
    );
  }
}

class _SheetFilterPill extends StatelessWidget {
  const _SheetFilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final foreground = selected ? hx.primary : hx.secondary;

    return HxPill(
      selected: selected,
      onTap: onTap,
      padding: const EdgeInsets.symmetric(
        horizontal: HxSpace.x3 + 2,
        vertical: HxSpace.x2,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 15, color: foreground),
            const SizedBox(width: 6),
          ],
          Text(
            label,
            style: TextStyle(
              color: foreground,
              fontSize: 13,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _ExerciseLibraryTile extends ConsumerWidget {
  final ExerciseCatalogData exercise;
  final int? usageCount;
  final VoidCallback onTap;

  const _ExerciseLibraryTile({
    required this.exercise,
    this.usageCount,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final affinity =
        ref.watch(exerciseAffinityProvider(exercise.id)).asData?.value ??
        ExerciseAffinity.okay;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.outlineVariant.withValues(alpha: 0.35),
        ),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                ExerciseArtwork(exercise: exercise, size: 48, radius: 12),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        exercise.name,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              '${exercise.primaryMuscle} • ${exercise.equipment}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: AppColors.secondary,
                                fontSize: 12,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          _AffinityBadge(
                            affinity: affinity,
                            onTap: () => ExerciseAffinitySheet.show(
                              context,
                              exercise: exercise,
                              currentAffinity: affinity,
                            ),
                          ),
                          if (usageCount != null && usageCount! > 0)
                            _SmallBadge(
                              label:
                                  '$usageCount ${usageCount == 1 ? 'workout' : 'workouts'}',
                            ),
                          if (exercise.isCustom)
                            const _SmallBadge(label: 'Custom'),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.chevron_right_rounded,
                  color: hx.onSurfaceVariant,
                  size: 20,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AffinityBadge extends StatelessWidget {
  const _AffinityBadge({required this.affinity, this.onTap});

  final ExerciseAffinity affinity;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final (category, icon) = ExerciseAffinitySheet.visualFor(affinity);
    final color = context.hxInk(category);
    final badge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .13),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: .25), width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: color),
          const SizedBox(width: 3),
          Text(
            affinity.label,
            style: TextStyle(
              color: color,
              fontSize: 10,
              fontWeight: FontWeight.bold,
            ),
          ),
          if (onTap != null) ...[
            const SizedBox(width: 2),
            Icon(Icons.keyboard_arrow_down_rounded, size: 12, color: color),
          ],
        ],
      ),
    );

    if (onTap == null) return badge;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: badge,
      ),
    );
  }
}

class _SmallBadge extends StatelessWidget {
  const _SmallBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final color = context.hx.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}

/// Assigns a popularity tier for catalog browse sorting.
///
/// Tier 1: Universal core staples (Big 3 lifts, pull-ups, rows, curls, dips...)
/// Tier 2: Highly popular gym movements (dumbbell presses, extensions, cable work...)
/// Tier 3: Compound exercises
/// Tier 4: Other / niche variations
int _exercisePopularityTier(ExerciseCatalogData e) {
  final nameLower = e.name.toLowerCase();

  const tier1Names = {
    'barbell bench press',
    'bench press',
    'back squat',
    'squat',
    'deadlift',
    'barbell deadlift',
    'overhead press',
    'barbell overhead press',
    'pull-up',
    'pull up',
    'lat pulldown',
    'barbell row',
    'incline dumbbell press',
    'romanian deadlift',
    'leg press',
    'dumbbell curl',
    'lateral raise',
    'dumbbell lateral raise',
    'cable triceps pushdown',
    'triceps pushdown',
    'dips',
  };

  const tier2Names = {
    'dumbbell bench press',
    'incline barbell press',
    'machine chest press',
    'cable fly',
    'push-up',
    'front squat',
    'bulgarian split squat',
    'leg extension',
    'lying leg curl',
    'seated leg curl',
    'hip thrust',
    'walking lunge',
    'seated cable row',
    'dumbbell row',
    'face pull',
    'seated dumbbell press',
    'cable lateral raise',
    'rear delt fly',
    'barbell curl',
    'hammer curl',
    'overhead triceps extension',
    'skullcrusher',
    'plank',
    'hanging leg raise',
    'cable crunch',
    'standing calf raise',
    'preacher curl',
    'incline curl',
    't-bar row',
    'hack squat',
  };

  if (tier1Names.contains(nameLower)) return 1;
  if (tier2Names.contains(nameLower)) return 2;
  if (e.mechanics == 'compound') return 3;
  return 4;
}
