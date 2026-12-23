import 'package:flutter/material.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/workouts/domain/equipment_variants.dart';
import 'package:herculex/features/workouts/presentation/widgets/equipment_icon.dart';
import 'package:herculex/features/workouts/presentation/widgets/exercise_artwork.dart';

/// Pill-shaped equipment & style selector shown when adding an exercise with
/// multiple equipment choices or tapping "Change equipment" on an active card.
/// The choice is stored per log entry as `workout_exercises.equipment_variant`.
class EquipmentVariantSheet extends StatelessWidget {
  final ExerciseCatalogData exercise;
  final String? currentVariant;

  const EquipmentVariantSheet({
    super.key,
    required this.exercise,
    this.currentVariant,
  });

  /// Returns the chosen variant id, or null if dismissed. Skips the prompt
  /// (returning the catalog modality) when only one option makes sense.
  static Future<String?> show(
    BuildContext context,
    ExerciseCatalogData exercise, {
    String? currentVariant,
  }) {
    final options = optionsFor(exercise);
    if (options.length <= 1) {
      return Future.value(exercise.modality);
    }
    return showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => EquipmentVariantSheet(
        exercise: exercise,
        currentVariant: currentVariant,
      ),
    );
  }

  // Keep equipment icons in one place so the post-pick prompt and the
  // family-style chooser use the same visual language.
  static const _icons = <String, IconData>{
    'barbell': Icons.horizontal_rule,
    'dumbbell': Icons.fitness_center,
    'smith': Icons.view_column,
    'cable': Icons.cable,
    'machine_plate': Icons.settings_outlined,
    'machine_selectorized': Icons.tune,
    'kettlebell': Icons.sports_handball,
    'band': Icons.gesture,
    'bodyweight': Icons.accessibility_new,
    'weighted': Icons.add_circle_outline,
    'other': Icons.more_horiz,
  };

  static IconData iconFor(String variant) =>
      _icons[variant] ?? Icons.fitness_center_outlined;

  static Widget iconWidget(String variant, {double size = 20, Color? color}) =>
      EquipmentGlyph(
        variant: variant,
        size: size,
        color: color ?? AppColors.secondary,
      );

  static String labelFor(String variant) => equipmentVariantLabel(variant);

  /// Plausible equipment options per exercise, catalog default first.
  static List<String> optionsFor(ExerciseCatalogData exercise) =>
      equipmentVariantsFor(exercise);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final options = optionsFor(exercise);
    final activeVariant = currentVariant ?? exercise.modality;

    return Container(
      decoration: BoxDecoration(
        color:
            theme.bottomSheetTheme.backgroundColor ??
            AppColors.surfaceContainerLowest,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.outlineVariant.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  ExerciseArtwork(
                    exercise: exercise,
                    size: 40,
                    radius: 12,
                    equipmentVariant: activeVariant,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          exercise.name,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          currentVariant != null
                              ? 'Switch equipment or style'
                              : 'Choose equipment or style',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.secondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Flexible(
                child: SingleChildScrollView(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 10,
                    children: [
                      for (final option in options)
                        EquipmentPill(
                          label: labelFor(option),
                          variant: option,
                          selected: option == activeVariant,
                          onTap: () => Navigator.of(context).pop(option),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Reusable stadium pill button representing a single equipment or style option
/// (e.g. Bodyweight, Weighted, Band, Kettlebell, Dumbbell, High-Bar, Low-Bar).
class EquipmentPill extends StatelessWidget {
  final String label;
  final String? variant;
  final ExerciseCatalogData? thumbnailExercise;
  final bool selected;
  final String? badge;
  final VoidCallback onTap;

  const EquipmentPill({
    super.key,
    required this.label,
    required this.onTap,
    this.variant,
    this.thumbnailExercise,
    this.selected = false,
    this.badge,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final fillColor = selected
        ? AppColors.primary
        : (isDark ? AppColors.surfaceVariant : AppColors.surfaceContainer);
    final borderColor = selected
        ? AppColors.primary
        : AppColors.outlineVariant.withValues(alpha: 0.45);
    final fgColor = selected
        ? context.hxSwap(Colors.white, (hx) => hx.onPrimary)
        : (theme.textTheme.titleSmall?.color ?? AppColors.onSurface);
    final iconColor = selected
        ? context.hxSwap(Colors.white, (hx) => hx.onPrimary)
        : AppColors.primary;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          constraints: const BoxConstraints(minHeight: 42),
          padding: EdgeInsets.fromLTRB(
            thumbnailExercise != null ? 6 : 14,
            8,
            14,
            8,
          ),
          decoration: BoxDecoration(
            color: fillColor,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: borderColor, width: selected ? 1.5 : 1),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (thumbnailExercise != null) ...[
                ExerciseArtwork(
                  exercise: thumbnailExercise!,
                  size: 28,
                  radius: 999,
                  equipmentVariant: variant,
                ),
                const SizedBox(width: 8),
              ] else if (variant != null) ...[
                EquipmentGlyph(variant: variant!, size: 18, color: iconColor),
                const SizedBox(width: 8),
              ],
              Text(
                label,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: fgColor,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                ),
              ),
              if (badge != null) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: selected
                        ? context
                              .hxSwap(Colors.white, (hx) => hx.onPrimary)
                              .withValues(alpha: 0.22)
                        : AppColors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    badge!,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: selected
                          ? context.hxSwap(Colors.white, (hx) => hx.onPrimary)
                          : AppColors.primary,
                      fontWeight: FontWeight.w700,
                      fontSize: 10,
                    ),
                  ),
                ),
              ] else if (selected) ...[
                const SizedBox(width: 6),
                Icon(
                  Icons.check_rounded,
                  size: 16,
                  color: context.hxSwap(Colors.white, (hx) => hx.onPrimary),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
