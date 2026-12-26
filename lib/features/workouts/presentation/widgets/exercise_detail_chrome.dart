import 'package:flutter/material.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/theme/haptics.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/workouts/domain/logging_metric.dart';
import 'package:herculex/features/workouts/presentation/widgets/exercise_artwork.dart';

/// The display face the design sets titles and numbers in.
TextStyle exerciseDisplayStyle(
  BuildContext context,
  double size, {
  Color? color,
}) => TextStyle(
  fontFamily: context.hxLook.fontDisplay,
  fontSize: size,
  fontWeight: FontWeight.w700,
  fontVariations: const [FontVariation('wght', 700)],
  fontFeatures: const [FontFeature.tabularFigures()],
  height: 1.15,
  color: color ?? context.hx.onSurface,
);

TextStyle exerciseTextStyle(
  BuildContext context,
  double size, {
  FontWeight weight = FontWeight.w700,
  Color? color,
}) => TextStyle(
  fontFamily: context.hxLook.fontBody,
  fontSize: size,
  fontWeight: weight,
  fontVariations: [FontVariation('wght', weight.value.toDouble())],
  fontFeatures: const [FontFeature.tabularFigures()],
  color: color ?? context.hx.onSurface,
);

/// The rounded card every block of the exercise screen sits on.
class ExercisePanel extends StatelessWidget {
  const ExercisePanel({
    super.key,
    required this.child,
    this.radius = 24,
    this.padding = const EdgeInsets.all(16),
    this.borderColor,
  });

  final Widget child;
  final double radius;
  final EdgeInsets padding;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: hx.surfaceContainer,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor ?? hx.outlineVariant),
      ),
      child: child,
    );
  }
}

/// Section title inside a panel.
class ExercisePanelTitle extends StatelessWidget {
  const ExercisePanelTitle(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) => Text(
    title,
    style: exerciseTextStyle(context, 17, weight: FontWeight.w800),
  );
}

/// Artwork, name and muscles. The overview shows it large with chips; the
/// other tabs compact, to give their content the room.
class ExerciseDetailHeader extends StatelessWidget {
  const ExerciseDetailHeader({
    super.key,
    required this.exercise,
    required this.muscles,
    required this.metric,
    this.compact = false,
  });

  final ExerciseCatalogData exercise;
  final List<String> muscles;
  final LoggingMetric metric;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final art = compact ? 52.0 : 88.0;
    return Row(
      children: [
        ExerciseArtwork(
          exercise: exercise,
          size: art,
          radius: compact ? 16 : 24,
        ),
        SizedBox(width: compact ? 12 : 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                exercise.name,
                style: exerciseDisplayStyle(context, compact ? 22 : 26),
              ),
              const SizedBox(height: 4),
              Text(
                muscles.join(' · '),
                style: exerciseTextStyle(
                  context,
                  compact ? 13 : 14,
                  weight: FontWeight.w600,
                  color: hx.secondary,
                ),
              ),
              if (!compact) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final label in [
                      exercise.equipment,
                      metric.label,
                      if (exercise.isCustom) 'Custom',
                    ])
                      _HeaderChip(label),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _HeaderChip extends StatelessWidget {
  const _HeaderChip(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: hx.surfaceVariant,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        label,
        style: exerciseTextStyle(context, 12, color: hx.onSurfaceVariant),
      ),
    );
  }
}

enum ExerciseDetailTab {
  overview('Overview'),
  history('History'),
  setup('Setup');

  const ExerciseDetailTab(this.label);
  final String label;
}

/// The Overview / History / Setup switch with a sliding pill indicator.
class ExerciseDetailTabs extends StatelessWidget {
  const ExerciseDetailTabs({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  final ExerciseDetailTab selected;
  final ValueChanged<ExerciseDetailTab> onSelected;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final tabs = ExerciseDetailTab.values;
    final index = tabs.indexOf(selected);
    final duration = HxMotion.isReduced(context)
        ? Duration.zero
        : HxMotion.base;
    final alignX = tabs.length <= 1
        ? 0.0
        : -1.0 + (2.0 * index) / (tabs.length - 1);

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: hx.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: hx.outlineVariant),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: AnimatedAlign(
              alignment: Alignment(alignX, 0),
              duration: duration,
              curve: HxMotion.emphasized,
              child: FractionallySizedBox(
                widthFactor: 1 / tabs.length,
                heightFactor: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: hx.primary,
                    borderRadius: BorderRadius.circular(22),
                  ),
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (final tab in tabs)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: tab == selected,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        if (tab == selected) return;
                        Haptics.selection();
                        onSelected(tab);
                      },
                      child: SizedBox(
                        height: 44,
                        child: Center(
                          child: AnimatedDefaultTextStyle(
                            duration: duration,
                            curve: HxMotion.emphasized,
                            style: exerciseTextStyle(
                              context,
                              14,
                              weight: tab == selected
                                  ? FontWeight.w800
                                  : FontWeight.w700,
                              color: tab == selected
                                  ? hx.onPrimary
                                  : hx.onSurfaceVariant,
                            ),
                            child: Text(tab.label),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Horizontal filter chips for exercises with multiple logged variations.
class ExerciseVariantFilterBar extends StatelessWidget {
  const ExerciseVariantFilterBar({
    super.key,
    required this.variants,
    required this.selected,
    required this.onSelected,
    required this.labelOf,
    this.allLabel = 'All variations',
  });

  final List<String> variants;
  final String? selected;
  final ValueChanged<String?> onSelected;
  final String Function(String) labelOf;
  final String allLabel;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final duration = HxMotion.isReduced(context)
        ? Duration.zero
        : HxMotion.fast;

    Widget chip(String? value, String label) {
      final isSelected = selected == value;
      return Semantics(
        button: true,
        selected: isSelected,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (isSelected) return;
            Haptics.selection();
            onSelected(value);
          },
          child: AnimatedContainer(
            duration: duration,
            curve: HxMotion.emphasized,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: isSelected
                  ? hx.primaryContainer
                  : hx.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: isSelected ? hx.primaryText : hx.outlineVariant,
              ),
            ),
            child: Text(
              label,
              style: exerciseTextStyle(
                context,
                13,
                weight: FontWeight.w800,
                color: isSelected ? hx.onSurface : hx.onSurfaceVariant,
              ),
            ),
          ),
        ),
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      // Scrolled pills run on to the screen edge, not cut at the margin.
      clipBehavior: Clip.none,
      child: Row(
        children: [
          chip(null, allLabel),
          for (final variant in variants) ...[
            const SizedBox(width: 6),
            chip(variant, labelOf(variant)),
          ],
        ],
      ),
    );
  }
}

/// Shown in place of progress before the exercise has been trained.
class ExerciseNoHistory extends StatelessWidget {
  const ExerciseNoHistory({super.key});

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    return ExercisePanel(
      child: Row(
        children: [
          Icon(Icons.insights_outlined, color: hx.secondary),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Finish a workout with this exercise to see your progress and '
              'history here.',
              style: exerciseTextStyle(
                context,
                14,
                weight: FontWeight.w600,
                color: hx.secondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
