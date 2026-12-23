import 'package:flutter/material.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/workouts/domain/equipment_variants.dart';
import 'package:herculex/features/workouts/domain/exercise_progress.dart';
import 'package:herculex/features/workouts/presentation/widgets/exercise_detail_chrome.dart';
import 'package:herculex/features/workouts/presentation/widgets/exercise_progress_format.dart';
import 'package:intl/intl.dart' show DateFormat;

/// Text and icons on a solid gold or amber badge.
Color _onBadge(HxColors hx) => hx.isDark ? hx.background : hx.surfaceContainer;

/// One session: a summary line that opens into its set table.
class ExerciseHistorySessionCard extends StatelessWidget {
  const ExerciseHistorySessionCard({
    super.key,
    required this.entry,
    required this.format,
    required this.expanded,
    required this.onToggle,
    required this.onOpenWorkout,
    this.showVariant = false,
  });

  final ExerciseSessionEntry entry;
  final ExerciseProgressFormat format;
  final bool expanded;
  final VoidCallback onToggle;
  final VoidCallback onOpenWorkout;
  final bool showVariant;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    return ExercisePanel(
      radius: 22,
      padding: EdgeInsets.zero,
      borderColor: expanded ? hx.outline : hx.outlineVariant,
      child: Column(
        children: [
          Semantics(
            button: true,
            expanded: expanded,
            child: InkWell(
              borderRadius: BorderRadius.circular(22),
              onTap: onToggle,
              child: _Summary(
                entry: entry,
                format: format,
                expanded: expanded,
                showVariant: showVariant,
              ),
            ),
          ),
          AnimatedSize(
            duration: MediaQuery.of(context).disableAnimations
                ? Duration.zero
                : HxMotion.base,
            curve: HxMotion.emphasized,
            alignment: Alignment.topCenter,
            child: expanded
                ? _SetTable(
                    entry: entry,
                    format: format,
                    onOpenWorkout: onOpenWorkout,
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({
    required this.entry,
    required this.format,
    required this.expanded,
    required this.showVariant,
  });

  final ExerciseSessionEntry entry;
  final ExerciseProgressFormat format;
  final bool expanded;
  final bool showVariant;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final change = entry.change;
    final tone = change == null
        ? null
        : switch (change.direction) {
            1 => hx.success,
            -1 => hx.warning,
            _ => hx.onSurfaceVariant,
          };

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 48,
            constraints: const BoxConstraints(minHeight: 54),
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              color: hx.surfaceVariant,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '${entry.date.day}',
                  style: exerciseDisplayStyle(context, 20),
                ),
                Text(
                  DateFormat('EEE').format(entry.date).toUpperCase(),
                  style: exerciseTextStyle(
                    context,
                    11,
                    weight: FontWeight.w800,
                    color: hx.secondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        entry.workoutName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: exerciseTextStyle(
                          context,
                          14,
                          color: hx.onSurfaceVariant,
                        ),
                      ),
                    ),
                    if (showVariant) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: entry.equipmentVariant == 'weighted'
                              ? hx.primaryContainer
                              : hx.surfaceVariant,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          equipmentVariantLabel(entry.equipmentVariant),
                          style: exerciseTextStyle(
                            context,
                            10,
                            weight: FontWeight.w800,
                            color: entry.equipmentVariant == 'weighted'
                                ? hx.primaryText
                                : hx.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                    if (entry.isRecord) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: context.hxSwap(
                            hx.macroFat,
                            (hx) => hx.macroFatText,
                          ),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'PR',
                          style: exerciseTextStyle(
                            context,
                            11,
                            weight: FontWeight.w800,
                            color: _onBadge(hx),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                Text(
                  format.set(entry.topSet),
                  style: exerciseDisplayStyle(context, 19),
                ),
                Text(
                  format.sessionMeta(entry),
                  style: exerciseTextStyle(context, 12, color: hx.secondary),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (change != null) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: change.direction == 0
                        ? hx.surfaceVariant
                        : tone!.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    format.changeChip(change),
                    style: exerciseTextStyle(
                      context,
                      12,
                      weight: FontWeight.w800,
                      color: tone,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
              ],
              Icon(
                expanded
                    ? Icons.keyboard_arrow_up_rounded
                    : Icons.keyboard_arrow_down_rounded,
                size: 20,
                color: hx.secondary,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SetTable extends StatelessWidget {
  const _SetTable({
    required this.entry,
    required this.format,
    required this.onOpenWorkout,
  });

  final ExerciseSessionEntry entry;
  final ExerciseProgressFormat format;
  final VoidCallback onOpenWorkout;

  String get _valueHeading => switch (format.measure) {
    ExerciseMeasure.e1rm => 'WEIGHT × REPS',
    ExerciseMeasure.reps => 'REPS',
    ExerciseMeasure.duration => 'TIME',
    ExerciseMeasure.distance => 'DISTANCE',
    ExerciseMeasure.calories => 'CALORIES',
  };

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final showE1rm = format.measure == ExerciseMeasure.e1rm;
    final showRpe = entry.sets.any((line) => line.resolved.set.rpeX10 != null);
    final heading = exerciseTextStyle(
      context,
      11,
      weight: FontWeight.w800,
      color: hx.secondary,
    );

    Widget row({
      required Widget badge,
      required Widget value,
      required Widget e1rm,
      required Widget rpe,
    }) => Row(
      children: [
        SizedBox(width: 40, child: badge),
        const SizedBox(width: 8),
        Expanded(child: value),
        if (showE1rm) SizedBox(width: 56, child: e1rm),
        if (showRpe) SizedBox(width: 44, child: rpe),
      ],
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
      child: Column(
        children: [
          Divider(height: 1, color: hx.outlineVariant),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
            child: row(
              badge: Text('SET', style: heading),
              value: Text(_valueHeading, style: heading),
              e1rm: Text('E1RM', style: heading, textAlign: TextAlign.right),
              rpe: Text('RPE', style: heading, textAlign: TextAlign.right),
            ),
          ),
          for (final line in entry.sets)
            Container(
              margin: const EdgeInsets.only(bottom: 4),
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
              decoration: BoxDecoration(
                color: line.isRecord
                    ? hx.macroFat.withValues(alpha: 0.12)
                    : hx.macroFat.withValues(alpha: 0),
                borderRadius: BorderRadius.circular(12),
              ),
              child: row(
                badge: Align(
                  alignment: Alignment.centerLeft,
                  child: _SetBadge(line),
                ),
                value: _value(context, line),
                e1rm: Text(
                  line.e1rmKg == null
                      ? '—'
                      : format.weight.formatValue(line.e1rmKg!, decimals: 0),
                  textAlign: TextAlign.right,
                  style: exerciseTextStyle(
                    context,
                    14,
                    color: hx.onSurfaceVariant,
                  ),
                ),
                rpe: Text(
                  _rpe(line.resolved.set.rpeX10),
                  textAlign: TextAlign.right,
                  style: exerciseTextStyle(context, 14, color: hx.secondary),
                ),
              ),
            ),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
            decoration: BoxDecoration(
              color: hx.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    format.comparison(entry),
                    style: exerciseTextStyle(
                      context,
                      12,
                      color: hx.onSurfaceVariant,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: onOpenWorkout,
                  child: Text(
                    'Open workout',
                    style: exerciseTextStyle(
                      context,
                      13,
                      weight: FontWeight.w800,
                      color: hx.primaryText,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _value(BuildContext context, ExerciseSetLine line) {
    final note = ExerciseProgressFormat.setNote(line.resolved);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          format.measure == ExerciseMeasure.e1rm
              ? format.loadTimesReps(line.resolved)
              : format.set(line.resolved),
          style: exerciseDisplayStyle(context, 16),
        ),
        if (note != null)
          Text(
            note,
            style: exerciseTextStyle(context, 11, color: context.hx.secondary),
          ),
      ],
    );
  }

  static String _rpe(int? rpeX10) {
    if (rpeX10 == null) return '';
    return rpeX10 % 10 == 0 ? '${rpeX10 ~/ 10}' : '${rpeX10 / 10}';
  }
}

class _SetBadge extends StatelessWidget {
  const _SetBadge(this.line);

  final ExerciseSetLine line;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final solid = line.isWarmup
        ? hx.warning
        : line.isRecord
        ? context.hxSwap(hx.macroFat, (hx) => hx.macroFatText)
        : null;
    return Container(
      constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
      alignment: Alignment.center,
      width: 26,
      decoration: BoxDecoration(
        color: solid ?? hx.surfaceVariant,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        line.label,
        style: exerciseTextStyle(
          context,
          12,
          weight: FontWeight.w800,
          color: solid == null ? hx.onSurface : _onBadge(hx),
        ),
      ),
    );
  }
}
