import 'package:flutter/material.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

/// The ways a workout from the phone's health store gets its exercises, each
/// with an icon and a line that says what it does. A null callback hides its
/// row.
class FoundWorkoutChoices extends StatelessWidget {
  const FoundWorkoutChoices({
    super.key,
    this.onTemplate,
    this.onPasteText,
    this.onPickExercises,
    this.onKeep,
  });

  final VoidCallback? onTemplate;
  final VoidCallback? onPasteText;
  final VoidCallback? onPickExercises;

  /// Saves the workout without exercises.
  final VoidCallback? onKeep;

  @override
  Widget build(BuildContext context) {
    final rows = [
      if (onTemplate case final onTap?)
        _ChoiceRow(
          icon: Icons.assignment_turned_in_outlined,
          title: 'I did one of my templates',
          subtitle: 'Pick it and its sets are filled in',
          onTap: onTap,
        ),
      if (onPasteText case final onTap?)
        _ChoiceRow(
          icon: Icons.content_paste_rounded,
          title: 'Paste text from another app',
          subtitle: 'Hevy, Strong, notes, a message',
          onTap: onTap,
        ),
      if (onPickExercises case final onTap?)
        _ChoiceRow(
          icon: Icons.fitness_center_rounded,
          title: 'Pick exercises',
          subtitle: 'Add them one by one',
          onTap: onTap,
        ),
      if (onKeep case final onTap?)
        _ChoiceRow(
          icon: Icons.timer_outlined,
          title: 'Save without exercises',
          subtitle: 'Only the time and calories',
          onTap: onTap,
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, row) in rows.indexed) ...[
          if (i > 0) Divider(height: 1, color: context.hx.outlineVariant),
          row,
        ],
      ],
    );
  }
}

class _ChoiceRow extends StatelessWidget {
  const _ChoiceRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final theme = Theme.of(context);
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        borderRadius: HxRadius.mdAll,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: HxSpace.x3),
          child: Row(
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: hx.domainTraining.withValues(alpha: 0.18),
                  borderRadius: HxRadius.mdAll,
                ),
                child: SizedBox.square(
                  dimension: 40,
                  child: Icon(icon, size: 22, color: hx.onSurface),
                ),
              ),
              const SizedBox(width: HxSpace.x3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: hx.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: hx.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}
