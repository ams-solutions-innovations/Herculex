import 'package:flutter/material.dart';

import 'package:herculex/design_system/theme/haptics.dart';
import 'package:herculex/features/workouts/domain/workout_icon_generator.dart';
import 'package:herculex/features/workouts/presentation/sheets/workout_icon_picker_sheet.dart';

/// Soft rounded badge displaying a workout or program emoji icon.
///
/// Optionally interactive via [onTap] so users can customize an icon directly
/// from session lists, active headers, templates, and training blocks.
class WorkoutIconBadge extends StatelessWidget {
  final String icon;
  final double size;
  final double? fontSize;
  final VoidCallback? onTap;
  final bool showEditHint;
  final String? tooltip;
  final bool circular;

  const WorkoutIconBadge({
    super.key,
    required this.icon,
    this.size = 42,
    this.fontSize,
    this.onTap,
    this.showEditHint = false,
    this.tooltip,
    this.circular = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final effectiveIcon =
        WorkoutIconGenerator.normalizeIcon(icon) ??
        WorkoutIconGenerator.defaultWorkoutIcon;
    final radius = BorderRadius.circular(circular ? size / 2 : size * 0.3);

    Widget badge = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer.withValues(alpha: 0.42),
        borderRadius: radius,
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: Text(
        effectiveIcon,
        style: TextStyle(fontSize: fontSize ?? size * 0.5, height: 1.1),
      ),
    );

    if (showEditHint) {
      badge = Stack(
        clipBehavior: Clip.none,
        children: [
          badge,
          Positioned(
            right: -3,
            bottom: -3,
            child: Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                shape: BoxShape.circle,
                border: Border.all(
                  color: theme.colorScheme.outlineVariant.withValues(
                    alpha: 0.6,
                  ),
                ),
              ),
              child: Icon(
                Icons.edit,
                size: 9,
                color: theme.colorScheme.primary,
              ),
            ),
          ),
        ],
      );
    }

    if (onTap != null) {
      badge = Material(
        color: Colors.transparent,
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: () {
            Haptics.selection();
            onTap!();
          },
          child: badge,
        ),
      );
    }

    if (tooltip != null && tooltip!.isNotEmpty) {
      return Tooltip(message: tooltip!, child: badge);
    }
    return badge;
  }
}

/// Compact inline selector used inside workout finish/edit dialogs and forms.
class WorkoutIconQuickStrip extends StatelessWidget {
  final String selectedIcon;
  final ValueChanged<String> onSelected;
  final String pickerTitle;

  const WorkoutIconQuickStrip({
    super.key,
    required this.selectedIcon,
    required this.onSelected,
    this.pickerTitle = 'Choose Workout Icon',
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final normalizedSelected =
        WorkoutIconGenerator.normalizeIcon(selectedIcon) ??
        WorkoutIconGenerator.defaultWorkoutIcon;

    final presetEmojis = WorkoutIconGenerator.choices
        .take(10)
        .map((c) => c.emoji)
        .toList(growable: true);
    if (!presetEmojis.contains(normalizedSelected)) {
      presetEmojis.insert(0, normalizedSelected);
    }

    return Row(
      children: [
        WorkoutIconBadge(
          icon: normalizedSelected,
          size: 42,
          showEditHint: true,
          tooltip: 'Customize icon',
          onTap: () async {
            final picked = await WorkoutIconPickerSheet.show(
              context,
              currentIcon: normalizedSelected,
              title: pickerTitle,
            );
            if (picked != null) {
              onSelected(picked);
            }
          },
        ),
        const SizedBox(width: 8),
        Expanded(
          child: SizedBox(
            height: 40,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var i = 0; i < presetEmojis.length; i++) ...[
                    if (i > 0) const SizedBox(width: 6),
                    Builder(
                      builder: (context) {
                        final emoji = presetEmojis[i];
                        final isSelected = emoji == normalizedSelected;
                        return InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () {
                            Haptics.selection();
                            onSelected(emoji);
                          },
                          child: Container(
                            width: 40,
                            height: 40,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? theme.colorScheme.primary.withValues(
                                      alpha: 0.16,
                                    )
                                  : theme.colorScheme.surfaceContainerHighest
                                        .withValues(alpha: 0.35),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: isSelected
                                    ? theme.colorScheme.primary
                                    : theme.colorScheme.outlineVariant
                                          .withValues(alpha: 0.4),
                                width: isSelected ? 1.5 : 1,
                              ),
                            ),
                            child: Text(
                              emoji,
                              style: const TextStyle(fontSize: 19),
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                  const SizedBox(width: 6),
                  InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () async {
                      Haptics.selection();
                      final picked = await WorkoutIconPickerSheet.show(
                        context,
                        currentIcon: normalizedSelected,
                        title: pickerTitle,
                      );
                      if (picked != null) {
                        onSelected(picked);
                      }
                    },
                    child: Container(
                      height: 40,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHighest
                            .withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: theme.colorScheme.outlineVariant.withValues(
                            alpha: 0.5,
                          ),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.add_reaction_outlined,
                            size: 16,
                            color: theme.colorScheme.primary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'More',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
