import 'package:flutter/material.dart';
import 'package:herculex/core/utils/clock_format.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/workouts/presentation/widgets/found_workout_choices.dart';
import 'package:intl/intl.dart';

/// What a workout imported from a health store holds, shown where its sets
/// would be: when, how long, the energy, and the notes the import wrote
/// (source, recording app, distance). From here it can be made a full workout.
class HealthSummaryCard extends StatelessWidget {
  final WorkoutSessionData session;
  final VoidCallback onPickExercises;

  /// Null hides the row.
  final VoidCallback? onTemplate;
  final VoidCallback? onPasteText;

  const HealthSummaryCard({
    super.key,
    required this.session,
    required this.onPickExercises,
    this.onTemplate,
    this.onPasteText,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final end = session.endedAt;
    final figures = [
      if (end != null) '${end.difference(session.startedAt).inMinutes} min',
      if (session.caloriesBurned case final kcal?) '$kcal kcal',
    ];
    return Padding(
      padding: const EdgeInsets.all(HxSpace.x4),
      child: HxCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${DateFormat('EEEE, MMM d, yyyy').format(session.startedAt)} · '
              '${formatClockTime(context, session.startedAt)}',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: HxSpace.x2),
            Text(figures.join(' · '), style: theme.textTheme.titleLarge),
            const SizedBox(height: HxSpace.x3),
            for (final line in (session.notes ?? '').split('\n'))
              if (line.isNotEmpty)
                Text(line, style: theme.textTheme.bodyMedium),
            const SizedBox(height: HxSpace.x3),
            Text(
              'What did you do?',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            FoundWorkoutChoices(
              onTemplate: onTemplate,
              onPasteText: onPasteText,
              onPickExercises: onPickExercises,
            ),
          ],
        ),
      ),
    );
  }
}
