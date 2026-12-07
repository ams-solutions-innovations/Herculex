import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/components/premium_button.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/features/programs/application/marketplace_providers.dart';
import 'package:herculex/features/programs/application/programs_providers.dart';
import 'package:herculex/features/programs/domain/periodization.dart';
import 'package:herculex/features/programs/domain/preset_program.dart';
import 'package:herculex/features/programs/domain/program_csv.dart';
import 'package:herculex/features/programs/domain/program_muscle_volume.dart';
import 'package:herculex/features/programs/domain/program_personalizer.dart';
import 'package:herculex/features/programs/domain/wave_label.dart';
import 'package:herculex/features/programs/presentation/widgets/program_muscle_volume_card.dart';
import 'package:herculex/features/programs/presentation/widgets/program_personalization_card.dart';
import 'package:herculex/features/workouts/presentation/widgets/exercise_artwork.dart';

class ProgramPreviewView extends ConsumerStatefulWidget {
  final PresetProgramMeta meta;

  const ProgramPreviewView({super.key, required this.meta});

  @override
  ConsumerState<ProgramPreviewView> createState() => _ProgramPreviewViewState();
}

class _ProgramPreviewViewState extends ConsumerState<ProgramPreviewView> {
  bool _importing = false;
  int _selectedWeekIndex = 0;
  ProgramPersonalizationOptions _personalization =
      const ProgramPersonalizationOptions();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final docAsync = ref.watch(presetProgramDocumentProvider(widget.meta));
    final catalogDataAsync = ref.watch(marketplaceExerciseCatalogProvider);
    final personalizableAsync = ref.watch(
      personalizableExerciseCatalogProvider,
    );
    final exerciseToMuscleAsync = ref.watch(
      marketplaceExerciseToMuscleProvider,
    );
    final affinitiesAsync = ref.watch(allGlobalExerciseAffinitiesProvider);
    final profileAsync = ref.watch(profileProvider);

    final rawDoc = docAsync.valueOrNull;
    final personalized = rawDoc == null
        ? null
        : ProgramPersonalizer.personalize(
            document: rawDoc,
            catalog: personalizableAsync.valueOrNull ?? const [],
            affinities: affinitiesAsync.valueOrNull ?? const {},
            profile: profileAsync.valueOrNull,
            options: _personalization,
          );
    final effectiveDoc = personalized?.document;
    final activeSwaps = personalized?.activeSwapCount ?? 0;

    final catalogByName = _indexCatalogByName(
      catalogDataAsync.valueOrNull ?? const [],
    );

    return HxScreenShell(
      title: '${widget.meta.icon} ${widget.meta.name}',
      pinnedBottom: effectiveDoc != null
          ? PremiumButton(
              text: _importing
                  ? 'Adding…'
                  : activeSwaps > 0
                  ? 'Add block · $activeSwaps ${activeSwaps == 1 ? 'swap' : 'swaps'}'
                  : 'Add to my blocks',
              icon: Icons.add_circle_outline_rounded,
              onTap: _importing
                  ? () {}
                  : () => _onAddToMyBlocks(context, effectiveDoc),
            )
          : null,
      children: [
        docAsync.when(
          data: (_) => _buildBody(
            theme,
            personalized!,
            exerciseToMuscleAsync.valueOrNull,
            catalogByName,
          ),
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => Center(child: HxLoadError(err)),
        ),
      ],
    );
  }

  Map<String, ExerciseCatalogData> _indexCatalogByName(
    List<ExerciseCatalogData> catalog,
  ) {
    final map = <String, ExerciseCatalogData>{};
    for (final e in catalog) {
      map[e.name.toLowerCase()] = e;
      if (e.aka != null) {
        for (final alias in e.aka!.split(',')) {
          final k = alias.trim().toLowerCase();
          if (k.isNotEmpty) map.putIfAbsent(k, () => e);
        }
      }
    }
    return map;
  }

  Widget _buildBody(
    ThemeData theme,
    PersonalizedProgramResult personalized,
    Map<String, String>? exerciseToMuscle,
    Map<String, ExerciseCatalogData> catalogByName,
  ) {
    final doc = personalized.document;
    final model = PeriodizationModel.fromId(doc.periodizationModel);
    final segments = WaveSegments.previewSegmentsForCsv(doc);
    final selectedSegment = segments.isEmpty
        ? null
        : segments.firstWhere(
            (s) => s.contains(_selectedWeekIndex),
            orElse: () => segments.first,
          );
    final displayWeekIndex = selectedSegment?.representativeWeekIndex ?? 0;

    final breakdown = ProgramVolumeCalculator.computeFromCsv(
      doc,
      exerciseToMuscle: exerciseToMuscle,
    );
    final activeReplacementNames = {
      for (final s in personalized.swaps)
        if (s.enabled) s.replacementName.toLowerCase(): s,
    };
    final activeSwaps = personalized.activeSwapCount;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          widget.meta.description,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: AppColors.secondary,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '${doc.weeks} weeks · ${model.label} periodization',
          style: theme.textTheme.bodySmall?.copyWith(
            color: AppColors.primary,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (activeSwaps > 0) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Text(
                '✦',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.primary,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Adapted to your biomechanics or exercise preferences (edit below)',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.secondary,
                  ),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        ProgramMuscleVolumeCard(
          breakdown: breakdown,
          title: 'Weekly Volume per Muscle Group',
          initialExpanded: false,
        ),
        if (segments.length > 1) ...[
          _PreviewSegmentPicker(
            segments: segments,
            selectedSegment: selectedSegment!,
            onSelected: (seg) => setState(
              () => _selectedWeekIndex = seg.representativeWeekIndex,
            ),
          ),
          const SizedBox(height: 12),
        ],
        _buildWeekSection(
          theme,
          doc,
          displayWeekIndex,
          selectedSegment,
          segments.length,
          activeReplacementNames,
          catalogByName,
        ),
        ProgramPersonalizationCard(
          options: _personalization,
          result: personalized,
          initialExpanded: false,
          onOptionsChanged: (next) => setState(() => _personalization = next),
        ),
      ],
    );
  }

  Widget _buildWeekSection(
    ThemeData theme,
    ProgramCsvDocument doc,
    int weekIndex,
    PreviewWeekSegment? segment,
    int segmentCount,
    Map<String, ProgramExerciseSwap> activeSwapsByReplacement,
    Map<String, ExerciseCatalogData> catalogByName,
  ) {
    final weekRows = doc.rows.where((r) => r.weekIndex == weekIndex).toList();
    final dayKeys = <(int, String)>[];
    for (final row in weekRows) {
      final key = (row.dayOfWeek, row.dayName);
      if (!dayKeys.contains(key)) dayKeys.add(key);
    }

    final headerTitle = segment == null
        ? 'Week ${weekIndex + 1}'
        : segment.subtitle != null && segment.isWave
        ? 'Sample Week · ${segment.subtitle}'
        : segment.subtitle != null && segment.weekIndices.length > 1
        ? '${segment.title} · ${segment.subtitle}'
        : segment.title;

    final badgeText = segment != null && segment.isWave && segmentCount > 1
        ? 'Wave ${segmentCount > 1 ? '' : ''}'
        : null;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: AppColors.outlineVariant.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  headerTitle,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (badgeText != null && segment != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${segment.title} of $segmentCount',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          for (final dayKey in dayKeys)
            _buildDay(
              theme,
              weekRows,
              dayKey,
              activeSwapsByReplacement,
              catalogByName,
            ),
        ],
      ),
    );
  }

  Widget _buildDay(
    ThemeData theme,
    List<ProgramCsvRow> weekRows,
    (int, String) dayKey,
    Map<String, ProgramExerciseSwap> activeSwapsByReplacement,
    Map<String, ExerciseCatalogData> catalogByName,
  ) {
    final rows = weekRows
        .where((r) => (r.dayOfWeek, r.dayName) == dayKey)
        .toList();
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            dayKey.$2,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          for (final row in rows)
            _buildExerciseRow(
              theme,
              row,
              activeSwapsByReplacement,
              catalogByName,
            ),
        ],
      ),
    );
  }

  Widget _buildExerciseRow(
    ThemeData theme,
    ProgramCsvRow row,
    Map<String, ProgramExerciseSwap> activeSwapsByReplacement,
    Map<String, ExerciseCatalogData> catalogByName,
  ) {
    final ex = catalogByName[row.exerciseName.toLowerCase()];
    final swap = activeSwapsByReplacement[row.exerciseName.toLowerCase()];
    final isSwapped =
        swap != null &&
        (row.notes?.contains('Adapted from ${swap.originalName}') ?? false);

    final prescription =
        '${row.sets}×${_repsLabel(row)}'
        '${row.rpe != null ? ' · RPE ${row.rpe}' : ''}'
        '${row.percentOf1Rm != null ? ' · ${row.percentOf1Rm!.toStringAsFixed(0)}% 1RM' : ''}';

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          ex != null
              ? ExerciseArtwork(
                  exercise: ex,
                  size: 40,
                  radius: 10,
                  equipmentVariant: row.equipmentVariant,
                )
              : ExerciseArtwork.fromSlug(
                  slug: null,
                  size: 40,
                  radius: 10,
                  equipmentVariant: row.equipmentVariant,
                ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${isSwapped ? '✦ ' : ''}${row.exerciseName}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: isSwapped ? AppColors.primary : null,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  prescription,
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
  }

  String _repsLabel(ProgramCsvRow row) {
    if (row.repsMin == null && row.repsMax == null) return '?';
    if (row.repsMin == row.repsMax || row.repsMax == null) {
      return '${row.repsMin}';
    }
    return '${row.repsMin}-${row.repsMax}';
  }

  Future<void> _onAddToMyBlocks(
    BuildContext context,
    ProgramCsvDocument doc,
  ) async {
    final programsRepo = ref.read(programsRepositoryProvider);
    final existing = await programsRepo.getActivePrograms();
    final duplicate = existing.any((p) => p.name == doc.name);

    if (!context.mounted) return;
    if (duplicate) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('You already have this program'),
          content: const Text(
            'Import it again? This will create a second copy.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Import again'),
            ),
          ],
        ),
      );
      if (proceed != true) return;
    }

    if (!context.mounted) return;
    final gearInProgram = {for (final r in doc.rows) ...r.gear};
    Set<String> enabledGear = gearInProgram;
    if (gearInProgram.isNotEmpty) {
      final chosen = await showDialog<Set<String>>(
        context: context,
        builder: (ctx) {
          final picked = {...gearInProgram};
          return StatefulBuilder(
            builder: (ctx, setLocal) => AlertDialog(
              title: const Text('Optional gear'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'This program can use the items below. Untick what you '
                    "don't have or don't want to use; those exercises are "
                    'then done without it.',
                  ),
                  for (final g in ProgramGear.labels.keys.where(
                    gearInProgram.contains,
                  ))
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(ProgramGear.labels[g]!),
                      value: picked.contains(g),
                      onChanged: (v) => setLocal(() {
                        v == true ? picked.add(g) : picked.remove(g);
                      }),
                    ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(ctx, picked),
                  child: const Text('Continue'),
                ),
              ],
            ),
          );
        },
      );
      if (chosen == null) return;
      enabledGear = chosen;
    }

    if (!context.mounted) return;
    final now = DateTime.now();
    final startDate = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: now,
      lastDate: now.addDays(365),
    );
    if (startDate == null) return;

    if (!context.mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add to my blocks?'),
        content: const Text(
          'This will replace your currently planned schedule with this program, starting on the date you picked.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _importing = true);
    try {
      final programId = await ref
          .read(programCsvIoProvider)
          .importProgramDocument(
            doc,
            createdByUser: false,
            description: widget.meta.description,
            icon: widget.meta.icon,
            presetId: widget.meta.id,
            enabledGear: enabledGear,
          );
      // Activate before materializing so the Blocks tab lands on the block the
      // user just imported rather than an empty state.
      await programsRepo.setActiveProgram(programId);
      await programsRepo.materializeProgram(programId, startDate);
      ref.invalidate(activeProgramsProvider);

      if (!context.mounted) return;
      Navigator.pop(context);
      AppNotice.show(
        context,
        '${widget.meta.name} added to your training blocks',
      );
    } on ProgramCsvFormatException catch (e) {
      if (!context.mounted) return;
      AppNotice.show(context, e.message, kind: AppNoticeKind.error);
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }
}

class _PreviewSegmentPicker extends StatelessWidget {
  final List<PreviewWeekSegment> segments;
  final PreviewWeekSegment selectedSegment;
  final ValueChanged<PreviewWeekSegment> onSelected;

  const _PreviewSegmentPicker({
    required this.segments,
    required this.selectedSegment,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final chips = [
      for (final seg in segments)
        ChoiceChip(
          selected: seg.representativeWeekIndex ==
              selectedSegment.representativeWeekIndex,
          onSelected: (_) => onSelected(seg),
          showCheckmark: false,
          label: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                seg.title,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (seg.subtitle != null)
                Text(
                  seg.subtitle!,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppColors.secondary,
                  ),
                ),
            ],
          ),
        ),
    ];

    if (segments.length > 3) {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (var i = 0; i < chips.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              chips[i],
            ],
          ],
        ),
      );
    }

    return Wrap(spacing: 8, runSpacing: 8, children: chips);
  }
}
