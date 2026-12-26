import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/workouts/application/own_one_rep_max_provider.dart';
import 'package:herculex/features/workouts/domain/exercise_progress.dart';
import 'package:herculex/features/workouts/presentation/own_one_rep_max_dialog.dart';
import 'package:herculex/features/workouts/presentation/widgets/exercise_detail_chrome.dart';
import 'package:herculex/features/workouts/presentation/widgets/exercise_progress_format.dart';

/// The three headline figures above the tabs.
class ExerciseHeadlineTiles extends ConsumerWidget {
  const ExerciseHeadlineTiles({
    super.key,
    required this.exercise,
    required this.progress,
    required this.format,
    required this.now,
    this.showsWholeExercise = true,
  });

  final ExerciseCatalogData exercise;

  final ExerciseProgress progress;
  final ExerciseProgressFormat format;
  final DateTime now;

  /// False while the page is filtered to one variant or accessory.
  final bool showsWholeExercise;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hx = context.hx;
    final own = showsWholeExercise
        ? ref.watch(ownOneRepMaxesProvider).of(exercise)
        : null;
    final tiles = <Widget>[
      ..._performanceTiles(
        hx,
        own: own,
        onEdit: showsWholeExercise
            ? () => editOwnOneRepMax(
                context,
                ref,
                exercise: exercise,
                best: progress.bestMeasure,
                format: format,
              )
            : null,
      ),
    ];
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

  List<Widget> _performanceTiles(
    HxColors hx, {
    required double? own,
    required VoidCallback? onEdit,
  }) {
    final best = progress.bestMeasure;
    if (progress.isLoadScored) {
      final gain = progress.bestGainWithin(const Duration(days: 30), now);
      final bestSet = best?.set;
      final heaviest = progress.heaviest;
      final shown = own ?? best?.value;
      final oneRepMax = shown == null ? null : format.measured(shown);
      return [
        _HeadlineTile(
          label: own == null ? 'Est. 1RM' : '1RM',
          value: oneRepMax?.value ?? '—',
          unit: oneRepMax?.unit,
          onEdit: onEdit,
          editHint: 'Set your 1RM',
          caption: own != null
              ? 'Set by you'
              : gain != null
              ? '▲ ${format.weight.format(gain, decimals: 0)} · 30d'
              : best == null
              ? 'Needs 12 reps or fewer'
              : ExerciseProgressFormat.shortDate(best.date),
          captionColor: own == null && gain != null ? hx.success : null,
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
    this.onEdit,
    this.editHint,
  });

  final String label;
  final String value;
  final String? unit;
  final String caption;
  final Color? captionColor;

  /// Makes the tile a button with a pencil.
  final VoidCallback? onEdit;
  final String? editHint;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final onEdit = this.onEdit;
    final panel = ExercisePanel(
      radius: 20,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: exerciseTextStyle(context, 12, color: hx.secondary),
                ),
              ),
              if (onEdit != null)
                Icon(Icons.edit_outlined, size: 14, color: hx.primaryText),
            ],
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
    if (onEdit == null) return panel;
    return Semantics(
      button: true,
      hint: editHint,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onEdit,
        child: panel,
      ),
    );
  }
}

/// Sets a 1RM for an exercise that has no logged sets yet.
class OwnOneRepMaxButton extends ConsumerWidget {
  const OwnOneRepMaxButton({
    super.key,
    required this.exercise,
    required this.format,
  });

  final ExerciseCatalogData exercise;
  final ExerciseProgressFormat format;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final own = ref.watch(ownOneRepMaxesProvider).of(exercise);
    return OutlinedButton.icon(
      onPressed: () => editOwnOneRepMax(
        context,
        ref,
        exercise: exercise,
        best: null,
        format: format,
      ),
      icon: const Icon(Icons.edit_outlined, size: 18),
      label: Text(
        own == null
            ? 'Set your 1RM'
            : '1RM ${format.measuredText(own)} · Set by you',
      ),
    );
  }
}
