import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/utils/clock_format.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/workout_import/application/health_import_providers.dart';
import 'package:herculex/features/workout_import/domain/imported_workout.dart';
import 'package:intl/intl.dart';

/// "From Apple Health" (Android: Health Connect) on the import screen:
/// workouts recorded elsewhere, picked and confirmed by the user.
class HealthImportPanel extends ConsumerWidget {
  const HealthImportPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final source = ref.watch(healthImportSourceProvider);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('From ${source.label}', style: theme.textTheme.titleLarge),
        const SizedBox(height: HxSpace.x2),
        Text(
          'Workouts your watch or other apps recorded, as a summary: type, '
          'time, calories and distance. They have no sets, so PRs and volume '
          'stay as they are. Your weekly streak counts them.',
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: HxSpace.x4),
        const HxCard(child: _Body()),
      ],
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(healthImportControllerProvider);
    final controller = ref.read(healthImportControllerProvider.notifier);
    final theme = Theme.of(context);
    return switch (state) {
      HealthImportIdle() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Looks at the last ${ref.watch(healthImportDaysProvider)} days. '
            'Nothing is added until you confirm.',
          ),
          const SizedBox(height: HxSpace.x4),
          FilledButton(
            onPressed: controller.find,
            child: const Text('Continue'),
          ),
        ],
      ),
      HealthImportBusy(:final message) => Row(
        children: [
          const SizedBox.square(
            dimension: 24,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
          const SizedBox(width: HxSpace.x4),
          Expanded(child: Text(message)),
        ],
      ),
      HealthImportReady() => _Choose(state),
      HealthImportDone(:final workouts) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Added ${_count(workouts)}.',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: HxSpace.x4),
          FilledButton(onPressed: controller.reset, child: const Text('OK')),
        ],
      ),
      HealthImportFailed(:final message) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(message, style: TextStyle(color: theme.colorScheme.error)),
          const SizedBox(height: HxSpace.x4),
          FilledButton(
            onPressed: controller.find,
            child: const Text('Try again'),
          ),
        ],
      ),
    };
  }
}

class _Choose extends ConsumerWidget {
  final HealthImportReady state;
  const _Choose(this.state);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(healthImportControllerProvider.notifier);
    final source = ref.watch(healthImportSourceProvider);
    final theme = Theme.of(context);
    final preview = state.preview;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (preview.fresh.isEmpty) ...[
          Text('No new workouts found.', style: theme.textTheme.titleMedium),
          const SizedBox(height: HxSpace.x1),
          Text(
            'If you expected some, check that Herculex may read workouts in '
            '${source.label}.',
          ),
        ],
        // Newest first: what was just missed is what the user looks for.
        // The card paints its own background, which would hide a tile's ink.
        Material(
          type: MaterialType.transparency,
          child: Column(
            children: [
              for (final workout in preview.fresh.reversed)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: state.selected.contains(workout.externalId),
                  onChanged: (_) => controller.toggle(workout.externalId!),
                  title: Text(workout.title),
                  subtitle: Text(healthWorkoutSummary(context, workout)),
                ),
            ],
          ),
        ),
        if (preview.alreadyImported > 0)
          Text('${preview.alreadyImported} already imported, skipped.'),
        if (preview.overlapping > 0)
          Text('${preview.overlapping} already in Herculex, skipped.'),
        const SizedBox(height: HxSpace.x4),
        if (preview.fresh.isNotEmpty)
          FilledButton(
            onPressed: state.selected.isEmpty ? null : controller.confirm,
            child: Text('Import ${_count(state.selected.length)}'),
          ),
        TextButton(
          onPressed: controller.reset,
          child: Text(preview.fresh.isEmpty ? 'Close' : 'Cancel'),
        ),
      ],
    );
  }
}

/// "Tue, Dec 1 · 07:00 · 40 min · 410 kcal", the time on the app's clock.
String healthWorkoutSummary(BuildContext context, ImportedWorkout workout) => [
  DateFormat.MMMEd().format(workout.startedAt),
  formatClockTime(context, workout.startedAt),
  '${workout.endedAt.difference(workout.startedAt).inMinutes} min',
  if (workout.caloriesKcal case final kcal?) '$kcal kcal',
].join(' · ');

String _count(int workouts) =>
    workouts == 1 ? '1 workout' : '$workouts workouts';
