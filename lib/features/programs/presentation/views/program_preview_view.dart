import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/components/premium_button.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/features/programs/application/marketplace_providers.dart';
import 'package:herculex/features/programs/application/programs_providers.dart';
import 'package:herculex/features/programs/domain/periodization.dart';
import 'package:herculex/features/programs/domain/preset_program.dart';
import 'package:herculex/features/programs/domain/program_csv.dart';
import 'package:herculex/features/programs/domain/program_muscle_volume.dart';
import 'package:herculex/features/programs/presentation/widgets/program_muscle_volume_card.dart';

class ProgramPreviewView extends ConsumerStatefulWidget {
  final PresetProgramMeta meta;

  const ProgramPreviewView({super.key, required this.meta});

  @override
  ConsumerState<ProgramPreviewView> createState() => _ProgramPreviewViewState();
}

class _ProgramPreviewViewState extends ConsumerState<ProgramPreviewView> {
  bool _importing = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final docAsync = ref.watch(presetProgramDocumentProvider(widget.meta));
    final volumeAsync = ref.watch(presetProgramVolumeProvider(widget.meta));

    final doc = docAsync.valueOrNull;

    return HxScreenShell(
      title: widget.meta.name,
      pinnedBottom: doc != null
          ? Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: PremiumButton(
                text: _importing ? 'Adding…' : 'Add to my blocks',
                icon: Icons.add_circle_outline_rounded,
                onTap: _importing
                    ? () {}
                    : () => _onAddToMyBlocks(context, doc),
              ),
            )
          : null,
      children: [
        docAsync.when(
          data: (doc) => _buildBody(theme, doc, volumeAsync.value),
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => Center(child: HxLoadError(err)),
        ),
      ],
    );
  }

  Widget _buildBody(
    ThemeData theme,
    ProgramCsvDocument doc,
    ProgramVolumeBreakdown? volumeBreakdown,
  ) {
    final model = PeriodizationModel.fromId(doc.periodizationModel);
    final weekIndices = doc.rows.map((r) => r.weekIndex).toSet().toList()
      ..sort();
    final breakdown =
        volumeBreakdown ?? ProgramVolumeCalculator.computeFromCsv(doc);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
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
        const SizedBox(height: 16),
        ProgramMuscleVolumeCard(
          breakdown: breakdown,
          title: 'Weekly Volume per Muscle Group',
        ),
        const SizedBox(height: 16),
        for (final weekIndex in weekIndices)
          _buildWeekSection(theme, doc, weekIndex),
      ],
    );
  }

  Widget _buildWeekSection(
    ThemeData theme,
    ProgramCsvDocument doc,
    int weekIndex,
  ) {
    final weekRows = doc.rows.where((r) => r.weekIndex == weekIndex).toList();
    final dayKeys = <(int, String)>[];
    for (final row in weekRows) {
      final key = (row.dayOfWeek, row.dayName);
      if (!dayKeys.contains(key)) dayKeys.add(key);
    }

    return Container(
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
          Text(
            'Week ${weekIndex + 1}',
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          for (final dayKey in dayKeys) _buildDay(theme, weekRows, dayKey),
        ],
      ),
    );
  }

  Widget _buildDay(
    ThemeData theme,
    List<ProgramCsvRow> weekRows,
    (int, String) dayKey,
  ) {
    final rows = weekRows
        .where((r) => (r.dayOfWeek, r.dayName) == dayKey)
        .toList();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            dayKey.$2,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.only(left: 8, top: 2),
              child: Text(
                '${row.exerciseName} · ${row.sets}×${_repsLabel(row)}'
                '${row.rpe != null ? ' @ RPE ${row.rpe}' : ''}'
                '${row.percentOf1Rm != null ? ' @ ${row.percentOf1Rm!.toStringAsFixed(0)}% 1RM' : ''}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.secondary,
                ),
              ),
            ),
        ],
      ),
    );
  }

  String _repsLabel(ProgramCsvRow row) {
    if (row.repsMin == null && row.repsMax == null) return '?';
    if (row.repsMin == row.repsMax || row.repsMax == null)
      return '${row.repsMin}';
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
      final csv = await ref
          .read(presetCatalogRepositoryProvider)
          .loadCsv(widget.meta);
      final programId = await ref
          .read(programCsvIoProvider)
          .importProgram(
            csv,
            createdByUser: false,
            description: widget.meta.description,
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
