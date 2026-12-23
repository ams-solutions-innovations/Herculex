import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/analytics/application/analytics_providers.dart';
import 'package:herculex/features/analytics/domain/variant_performance.dart';
import 'package:herculex/features/workouts/application/exercise_progress_providers.dart';
import 'package:herculex/features/workouts/domain/equipment_variants.dart';
import 'package:herculex/features/workouts/domain/exercise_progress.dart';
import 'package:herculex/features/workouts/domain/logging_metric.dart';
import 'package:herculex/features/workouts/domain/next_session_preview.dart';
import 'package:herculex/features/workouts/presentation/sheets/progression_override_sheet.dart';
import 'package:herculex/features/workouts/presentation/widgets/exercise_analytics_cards.dart';
import 'package:herculex/features/workouts/presentation/widgets/exercise_detail_chrome.dart';
import 'package:herculex/features/workouts/presentation/widgets/exercise_progress_chart.dart';
import 'package:herculex/features/workouts/presentation/widgets/exercise_progress_format.dart';

/// Trend, next target, records and variant comparisons.
class ExerciseOverviewTab extends ConsumerWidget {
  const ExerciseOverviewTab({
    super.key,
    required this.exercise,
    required this.metric,
    required this.progress,
    required this.format,
    this.allVariants = const [],
    this.selectedVariant,
    this.onSelectVariant,
    this.selectedAccessory,
    this.onSelectAccessory,
  });

  final ExerciseCatalogData exercise;
  final LoggingMetric metric;
  final ExerciseProgress progress;
  final ExerciseProgressFormat format;
  final List<ExerciseVariantSummary> allVariants;
  final String? selectedVariant;
  final ValueChanged<String?>? onSelectVariant;
  final String? selectedAccessory;
  final ValueChanged<String?>? onSelectAccessory;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider).now();
    final next = ref.watch(nextSessionPreviewProvider(exercise.id)).valueOrNull;
    final byEquipment =
        ref.watch(equipmentPerformanceProvider(exercise.id)).valueOrNull ??
        const <PerformanceRecord>[];
    final byAccessory =
        ref.watch(accessoryPerformanceProvider(exercise.id)).valueOrNull ??
        const <PerformanceRecord>[];

    final sections = <Widget>[
      ExerciseHeadlineTiles(progress: progress, format: format, now: now),
      ExerciseProgressChartCard(progress: progress, format: format, now: now),
      if (allVariants.length > 1)
        _VariationSummaryCard(
          variants: allVariants,
          selectedVariant: selectedVariant,
          format: format,
          onSelectVariant: onSelectVariant,
        ),
      if (next != null)
        _NextSessionCard(exercise: exercise, next: next, format: format),
      _RecordsCard(progress: progress, format: format),
      if (progress.specialitySets.isNotEmpty)
        _SpecialitySetsCard(progress: progress, format: format),
      if (progress.isLoadScored) ...[
        if (byEquipment.any((r) => r.bestE1RmKg != null))
          _VariantBars(
            title: 'By equipment',
            records: byEquipment,
            format: format,
            labelOf: (record) => equipmentVariantLabel(record.label),
          ),
        // "Raw" alone compares nothing.
        if (byAccessory.any((r) => r.label != 'Raw' && r.bestE1RmKg != null))
          _VariantBars(
            title: 'By accessories',
            records: byAccessory,
            format: format,
            labelOf: (record) => record.label,
            selectedLabel: selectedAccessory,
            onSelectLabel: onSelectAccessory,
          ),
        ResistanceProfileCard(exerciseId: exercise.id, metric: metric),
      ],
      CalisthenicsStatsCard(exercise: exercise, metric: metric),
    ];

    return Column(
      children: [
        for (var i = 0; i < sections.length; i++) ...[
          if (i > 0) const SizedBox(height: 16),
          sections[i],
        ],
      ],
    );
  }
}

/// The three headline figures above the tabs.
class ExerciseHeadlineTiles extends StatelessWidget {
  const ExerciseHeadlineTiles({
    super.key,
    required this.progress,
    required this.format,
    required this.now,
  });

  final ExerciseProgress progress;
  final ExerciseProgressFormat format;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final tiles = <Widget>[..._performanceTiles(hx)];
    tiles.add(
      _HeadlineTile(
        label: 'Sessions',
        value: '${progress.sessions.length}',
        caption:
            'Last: ${ExerciseProgressFormat.daysAgo(progress.sessions.first.date, now)}',
      ),
    );
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < tiles.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(child: tiles[i]),
          ],
        ],
      ),
    );
  }

  List<Widget> _performanceTiles(HxColors hx) {
    final best = progress.bestMeasure;
    if (progress.isLoadScored) {
      final gain = progress.bestGainWithin(const Duration(days: 30), now);
      final bestSet = best?.set;
      final heaviest = progress.heaviest;
      final estimate = best == null ? null : format.measured(best.value);
      return [
        _HeadlineTile(
          label: 'Est. 1RM',
          value: estimate?.value ?? '—',
          unit: estimate?.unit,
          caption: gain != null
              ? '▲ ${format.weight.format(gain, decimals: 0)} · 30d'
              : best == null
              ? 'Needs 12 reps or fewer'
              : ExerciseProgressFormat.shortDate(best.date),
          captionColor: gain != null ? hx.success : null,
        ),
        if (bestSet != null)
          _HeadlineTile(
            label: 'Best set',
            value: format.weight.formatValue(shownLoadKg(bestSet)),
            unit: '× ${bestSet.set.reps}',
            caption: ExerciseProgressFormat.shortDate(best!.date),
          )
        else
          _HeadlineTile(
            label: 'Heaviest',
            value: heaviest == null
                ? '—'
                : format.weight.formatValue(heaviest.value),
            unit: heaviest == null ? null : format.weight.suffix,
            caption: heaviest == null
                ? ''
                : ExerciseProgressFormat.shortDate(heaviest.date),
          ),
      ];
    }
    final total = progress.bestSessionTotal;
    final bestParts = best == null ? null : format.measured(best.value);
    final totalParts = total == null ? null : format.measured(total.value);
    return [
      _HeadlineTile(
        label: 'Best set',
        value: bestParts?.value ?? '—',
        unit: bestParts?.unit,
        caption: best == null
            ? ''
            : ExerciseProgressFormat.shortDate(best.date),
      ),
      _HeadlineTile(
        label: 'Best session',
        value: totalParts?.value ?? '—',
        unit: totalParts?.unit,
        caption: total == null
            ? ''
            : ExerciseProgressFormat.shortDate(total.date),
      ),
    ];
  }
}

class _HeadlineTile extends StatelessWidget {
  const _HeadlineTile({
    required this.label,
    required this.value,
    required this.caption,
    this.unit,
    this.captionColor,
  });

  final String label;
  final String value;
  final String? unit;
  final String caption;
  final Color? captionColor;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    return ExercisePanel(
      radius: 20,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: exerciseTextStyle(context, 12, color: hx.secondary),
          ),
          const SizedBox(height: 2),
          // Long values shrink rather than wrap or clip on a narrow phone.
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text.rich(
              TextSpan(
                text: value,
                style: exerciseDisplayStyle(context, 24),
                children: [
                  if (unit != null && unit!.isNotEmpty)
                    TextSpan(
                      text: ' $unit',
                      style: exerciseDisplayStyle(
                        context,
                        14,
                        color: hx.secondary,
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            caption,
            style: exerciseTextStyle(
              context,
              12,
              color: captionColor ?? hx.secondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _NextSessionCard extends StatelessWidget {
  const _NextSessionCard({
    required this.exercise,
    required this.next,
    required this.format,
  });

  final ExerciseCatalogData exercise;
  final NextSessionPreview next;
  final ExerciseProgressFormat format;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final load = next.weightKg;
    final target = next.isAmrap
        ? (next.reps != null && next.reps! > 0 ? '${next.reps}+ reps' : 'AMRAP')
        : load != null && load > 0
        ? '${next.isAssistance ? 'Assist ' : (exercise.supportsWeightedBodyweight ? '+' : '')}'
              '${format.weight.format(load)} × ${next.reps}'
        : '${next.reps} reps';
    return Semantics(
      button: true,
      label: 'Next session. Change the progression strategy',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => ProgressionOverrideSheet.show(
          context,
          exerciseId: exercise.id,
          exerciseName: exercise.name,
        ),
        child: ExercisePanel(
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: hx.primaryContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(Icons.track_changes_rounded, color: hx.primaryText),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Next session · ${next.basis}',
                      style: exerciseTextStyle(
                        context,
                        12,
                        color: hx.secondary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text.rich(
                      TextSpan(
                        text: target,
                        style: exerciseDisplayStyle(context, 22),
                        children: [
                          TextSpan(
                            text:
                                ' × ${next.sets} ${next.sets == 1 ? 'set' : 'sets'}',
                            style: exerciseTextStyle(
                              context,
                              14,
                              color: hx.secondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: hx.secondary),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecordsCard extends StatelessWidget {
  const _RecordsCard({required this.progress, required this.format});

  final ExerciseProgress progress;
  final ExerciseProgressFormat format;

  @override
  Widget build(BuildContext context) {
    final best = progress.bestMeasure;
    final heaviest = progress.heaviest;
    final reps = progress.mostReps;
    final total = progress.bestSessionTotal;

    final rows = <(String, String, DateTime)>[
      if (progress.isLoadScored) ...[
        if (best != null)
          ('Best estimated 1RM', format.measuredText(best.value), best.date),
        if (heaviest?.set != null)
          ('Heaviest weight', format.set(heaviest!.set!), heaviest.date),
        if (reps?.set != null) ('Most reps', format.set(reps!.set!), reps.date),
        if (total != null)
          ('Best session volume', format.total(total.value), total.date),
      ] else ...[
        if (best != null)
          (
            'Best set',
            best.set == null
                ? format.measuredText(best.value)
                : format.set(best.set!),
            best.date,
          ),
        if (total != null)
          ('Best session total', format.total(total.value), total.date),
      ],
    ];
    if (rows.isEmpty) return const SizedBox.shrink();

    final hx = context.hx;
    return ExercisePanel(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ExercisePanelTitle('Personal records'),
          const SizedBox(height: 6),
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) Divider(height: 1, color: hx.outlineVariant),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: hx.macroFat.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.emoji_events_outlined,
                      size: 20,
                      color: hx.macroFatText,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          rows[i].$1,
                          style: exerciseTextStyle(
                            context,
                            13,
                            color: hx.secondary,
                          ),
                        ),
                        Text(
                          rows[i].$2,
                          style: exerciseDisplayStyle(context, 18),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    ExerciseProgressFormat.shortDate(rows[i].$3),
                    style: exerciseTextStyle(context, 13, color: hx.secondary),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Compares all logged loading/equipment variations (e.g. Bodyweight vs
/// Weighted, Barbell vs Dumbbell) and lets the user tap one to filter.
class _VariationSummaryCard extends StatelessWidget {
  const _VariationSummaryCard({
    required this.variants,
    required this.selectedVariant,
    required this.format,
    this.onSelectVariant,
  });

  final List<ExerciseVariantSummary> variants;
  final String? selectedVariant;
  final ExerciseProgressFormat format;
  final ValueChanged<String?>? onSelectVariant;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    return ExercisePanel(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(child: ExercisePanelTitle('By variation')),
              if (selectedVariant != null && onSelectVariant != null)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onSelectVariant!(null),
                  child: Text(
                    'Show all',
                    style: exerciseTextStyle(
                      context,
                      12,
                      weight: FontWeight.w800,
                      color: hx.primaryText,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < variants.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            _variationRow(context, variants[i]),
          ],
        ],
      ),
    );
  }

  Widget _variationRow(BuildContext context, ExerciseVariantSummary summary) {
    final hx = context.hx;
    final isSelected = selectedVariant == summary.variant;
    final label = equipmentVariantLabel(summary.variant);
    final sessionsText =
        '${summary.sessionCount} '
        '${summary.sessionCount == 1 ? 'session' : 'sessions'}';
    final bestText = format.set(summary.bestSet);
    final e1rmText = summary.bestE1rmKg == null
        ? null
        : 'e1RM ${format.weight.format(summary.bestE1rmKg!, decimals: 0)}';

    return Semantics(
      button: onSelectVariant != null,
      selected: isSelected,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onSelectVariant == null
            ? null
            : () => onSelectVariant!(isSelected ? null : summary.variant),
        child: AnimatedContainer(
          duration: MediaQuery.of(context).disableAnimations
              ? Duration.zero
              : HxMotion.fast,
          curve: HxMotion.emphasized,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: isSelected
                ? hx.primaryContainer
                : hx.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected ? hx.primaryText : hx.outlineVariant,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: summary.variant == 'weighted' || isSelected
                      ? hx.primary
                      : hx.secondary,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: exerciseTextStyle(
                        context,
                        14,
                        weight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      sessionsText,
                      style: exerciseTextStyle(
                        context,
                        12,
                        weight: FontWeight.w600,
                        color: hx.secondary,
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(bestText, style: exerciseDisplayStyle(context, 16)),
                  if (e1rmText != null)
                    Text(
                      e1rmText,
                      style: exerciseTextStyle(
                        context,
                        11,
                        weight: FontWeight.w600,
                        color: hx.secondary,
                      ),
                    ),
                ],
              ),
              if (onSelectVariant != null) ...[
                const SizedBox(width: 6),
                Icon(
                  isSelected
                      ? Icons.check_circle_rounded
                      : Icons.chevron_right_rounded,
                  size: 18,
                  color: isSelected ? hx.primaryText : hx.secondary,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Breakdown of non-standard working sets (drop sets, pause reps, myo reps, …).
class _SpecialitySetsCard extends StatelessWidget {
  const _SpecialitySetsCard({required this.progress, required this.format});

  final ExerciseProgress progress;
  final ExerciseProgressFormat format;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final totalWorking = progress.workingSets;
    final specialityTotal = progress.specialitySetCount;
    final sharePct = totalWorking == 0
        ? 0
        : (specialityTotal / totalWorking * 100).round();

    return ExercisePanel(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              const Expanded(child: ExercisePanelTitle('Speciality sets')),
              Text(
                '$specialityTotal of $totalWorking sets ($sharePct%)',
                style: exerciseTextStyle(context, 12, color: hx.secondary),
              ),
            ],
          ),
          const SizedBox(height: 6),
          for (var i = 0; i < progress.specialitySets.length; i++) ...[
            if (i > 0) Divider(height: 1, color: hx.outlineVariant),
            _row(context, progress.specialitySets[i]),
          ],
        ],
      ),
    );
  }

  Widget _row(BuildContext context, SpecialitySetSummary summary) {
    final hx = context.hx;
    final setsLabel =
        '${summary.setCount} ${summary.setCount == 1 ? 'set' : 'sets'}';
    final sessionsLabel =
        '${summary.sessionCount} ${summary.sessionCount == 1 ? 'session' : 'sessions'}';
    final e1rmText = summary.bestE1rmKg == null
        ? null
        : 'e1RM ${format.weight.format(summary.bestE1rmKg!, decimals: 0)}';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  summary.type.label,
                  style: exerciseTextStyle(
                    context,
                    14,
                    weight: FontWeight.w800,
                  ),
                ),
                Text(
                  '$setsLabel · $sessionsLabel',
                  style: exerciseTextStyle(context, 12, color: hx.secondary),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                format.set(summary.bestSet),
                style: exerciseDisplayStyle(context, 15),
              ),
              if (e1rmText != null)
                Text(
                  e1rmText,
                  style: exerciseTextStyle(context, 11, color: hx.secondary),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Best estimated 1RM per equipment or accessory variant, as bars.
class _VariantBars extends StatelessWidget {
  const _VariantBars({
    required this.title,
    required this.records,
    required this.format,
    required this.labelOf,
    this.selectedLabel,
    this.onSelectLabel,
  });

  final String title;
  final List<PerformanceRecord> records;
  final ExerciseProgressFormat format;
  final String Function(PerformanceRecord) labelOf;
  final String? selectedLabel;
  final ValueChanged<String?>? onSelectLabel;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final scored = [
      for (final record in records)
        if (record.bestE1RmKg != null) record,
    ];
    final peak = scored.fold<double>(
      0,
      (top, record) => record.bestE1RmKg! > top ? record.bestE1RmKg! : top,
    );
    return ExercisePanel(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(child: ExercisePanelTitle(title)),
              if (selectedLabel != null && onSelectLabel != null)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onSelectLabel!(null),
                  child: Text(
                    'Show all',
                    style: exerciseTextStyle(
                      context,
                      12,
                      weight: FontWeight.w800,
                      color: hx.primaryText,
                    ),
                  ),
                )
              else
                Text(
                  'best e1RM',
                  style: exerciseTextStyle(context, 12, color: hx.secondary),
                ),
            ],
          ),
          for (var i = 0; i < scored.length; i++) ...[
            const SizedBox(height: 10),
            _barRow(context, scored[i], i, peak),
          ],
        ],
      ),
    );
  }

  Widget _barRow(
    BuildContext context,
    PerformanceRecord record,
    int index,
    double peak,
  ) {
    final hx = context.hx;
    final isSelected = selectedLabel == record.label;
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  labelOf(record),
                  style: exerciseTextStyle(
                    context,
                    14,
                    weight: isSelected ? FontWeight.w800 : FontWeight.w600,
                    color: isSelected ? hx.primaryText : hx.onSurface,
                  ),
                ),
              ),
              Text(
                format.weight.format(record.bestE1RmKg!, decimals: 0),
                style: exerciseTextStyle(
                  context,
                  14,
                  weight: isSelected ? FontWeight.w800 : FontWeight.w600,
                  color: isSelected ? hx.primaryText : hx.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: peak == 0 ? 0 : record.bestE1RmKg! / peak,
              minHeight: 8,
              backgroundColor: hx.surfaceVariant,
              color: isSelected || index == 0 ? hx.primary : hx.primaryText,
            ),
          ),
        ],
      ),
    );
    if (onSelectLabel == null) return content;
    return Semantics(
      button: true,
      selected: isSelected,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => onSelectLabel!(isSelected ? null : record.label),
        child: content,
      ),
    );
  }
}
