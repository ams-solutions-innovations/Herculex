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
  });

  final ExerciseCatalogData exercise;
  final LoggingMetric metric;
  final ExerciseProgress progress;
  final ExerciseProgressFormat format;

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
      ExerciseProgressChartCard(progress: progress, format: format, now: now),
      if (next != null)
        _NextSessionCard(exercise: exercise, next: next, format: format),
      _RecordsCard(progress: progress, format: format),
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
    final target = load != null && load > 0
        ? '${next.isAssistance ? 'Assist ' : ''}'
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

/// Best estimated 1RM per equipment or accessory variant, as bars.
class _VariantBars extends StatelessWidget {
  const _VariantBars({
    required this.title,
    required this.records,
    required this.format,
    required this.labelOf,
  });

  final String title;
  final List<PerformanceRecord> records;
  final ExerciseProgressFormat format;
  final String Function(PerformanceRecord) labelOf;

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
              Text(
                'best e1RM',
                style: exerciseTextStyle(context, 12, color: hx.secondary),
              ),
            ],
          ),
          for (var i = 0; i < scored.length; i++) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Text(
                    labelOf(scored[i]),
                    style: exerciseTextStyle(context, 14),
                  ),
                ),
                Text(
                  format.weight.format(scored[i].bestE1RmKg!, decimals: 0),
                  style: exerciseTextStyle(
                    context,
                    14,
                    color: hx.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: peak == 0 ? 0 : scored[i].bestE1RmKg! / peak,
                minHeight: 8,
                backgroundColor: hx.surfaceVariant,
                color: i == 0 ? hx.primary : hx.primaryText,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
