import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/workout_import/application/health_import_providers.dart';
import 'package:herculex/features/workout_import/domain/health_workout.dart';
import 'package:herculex/features/workout_import/presentation/health_import_panel.dart';

/// Home: a recent workout done without Herculex, one tap to count it. Takes no
/// space when there is none.
class MissedWorkoutCard extends ConsumerWidget {
  const MissedWorkoutCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workout = ref.watch(missedHealthWorkoutProvider).valueOrNull;
    if (workout == null) return const SizedBox.shrink();
    final source = ref.watch(healthImportSourceProvider);
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: HxSpace.x6),
      child: HxCard(
        accent: context.hx.primary,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Workout found in ${source.label}',
                    style: theme.textTheme.labelLarge,
                  ),
                ),
                IconButton(
                  tooltip: 'Dismiss',
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: () => _dismiss(context, ref, workout),
                ),
              ],
            ),
            Text(workout.activity, style: theme.textTheme.titleLarge),
            const SizedBox(height: HxSpace.x1),
            Text(
              healthWorkoutSummary(workout.toImported()),
              style: theme.textTheme.bodyMedium,
            ),
            if (workout.appName.isNotEmpty)
              Text(
                'Recorded by ${workout.appName}',
                style: theme.textTheme.bodySmall,
              ),
            const SizedBox(height: HxSpace.x3),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton(
                onPressed: () => _add(context, ref, workout),
                child: const Text('Add'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _add(
    BuildContext context,
    WidgetRef ref,
    HealthWorkout workout,
  ) async {
    final notices = AppNotice.of(context);
    try {
      final entry = await ref.read(healthWorkoutImporterProvider).add([
        workout.toImported(),
      ]);
      if (entry.workouts > 0) {
        notices.show(
          '${workout.activity} added. Undo in Profile → Import workouts.',
        );
      }
    } on Exception catch (e) {
      notices.show(
        'Could not add the workout. ($e)',
        kind: AppNoticeKind.error,
      );
    }
    if (context.mounted) ref.invalidate(missedHealthWorkoutProvider);
  }

  Future<void> _dismiss(
    BuildContext context,
    WidgetRef ref,
    HealthWorkout workout,
  ) async {
    await ref.read(handledHealthWorkoutsStoreProvider).add([workout.id]);
    if (context.mounted) ref.invalidate(missedHealthWorkoutProvider);
  }
}
