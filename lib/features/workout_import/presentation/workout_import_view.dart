import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/workout_import/application/workout_import_providers.dart';
import 'package:herculex/features/workout_import/domain/import_log_entry.dart';
import 'package:herculex/features/workout_import/presentation/health_import_panel.dart';
import 'package:herculex/features/workout_import/presentation/hevy_routines_panel.dart';
import 'package:herculex/features/workout_import/presentation/import_log_list.dart';
import 'package:herculex/features/workout_import/presentation/replace_review_dialog.dart';
import 'package:intl/intl.dart';

const _csvFiles = XTypeGroup(
  label: 'CSV',
  extensions: ['csv'],
  mimeTypes: [
    'text/csv',
    'text/comma-separated-values',
    'application/csv',
    'application/vnd.ms-excel',
    'text/plain',
    'application/octet-stream',
  ],
  uniformTypeIdentifiers: [
    'public.comma-separated-values-text',
    'public.plain-text',
    'public.text',
  ],
);

/// Settings → Data & Library → Import workouts: bring in workouts logged in
/// Hevy or recorded in the phone's health store, and the logbook of past
/// imports with an Undo for each.
class WorkoutImportView extends ConsumerWidget {
  const WorkoutImportView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(workoutImportControllerProvider);
    final log = ref.watch(importLogProvider);
    final theme = Theme.of(context);
    return HxScreenShell(
      title: 'Import workouts',
      titleIcon: Icons.download_rounded,
      children: [
        const SizedBox(height: HxSpace.x4),
        Text('From Hevy', style: theme.textTheme.titleLarge),
        const SizedBox(height: HxSpace.x2),
        Text(
          'Your Hevy workouts become Herculex sessions, with every set. '
          'PRs, progress charts and history include them, and each one '
          'is marked "Imported from Hevy".',
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: HxSpace.x4),
        HxCard(child: _ImportPanel(state: state)),
        const HevyRoutinesPanel(),
        const SizedBox(height: HxSpace.x6),
        if (ref.watch(platformCapabilitiesProvider).hasHealthPlatform) ...[
          const HealthImportPanel(),
          const SizedBox(height: HxSpace.x6),
        ],
        Text('Import history', style: theme.textTheme.titleMedium),
        const SizedBox(height: HxSpace.x2),
        ImportLogList(entries: log, onUndo: (e) => _undo(context, ref, e)),
        const SizedBox(height: HxSpace.x8),
      ],
    );
  }

  Future<void> _undo(
    BuildContext context,
    WidgetRef ref,
    ImportLogEntry entry,
  ) async {
    final notices = AppNotice.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Undo this import?'),
        content: Text(
          'This deletes the ${entry.workouts} workouts it added from '
          '${entry.source.label}. Workouts you logged in Herculex are not '
          'touched.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Undo import'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final removed = await ref
        .read(workoutImportControllerProvider.notifier)
        .undo(entry);
    notices.show('Removed $removed imported workouts.');
  }
}

class _ImportPanel extends ConsumerWidget {
  final WorkoutImportState state;
  const _ImportPanel({required this.state});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(workoutImportControllerProvider.notifier);
    final theme = Theme.of(context);
    return switch (state) {
      ImportIdle() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '1. In Hevy, open Profile → Settings → Export & Import Data '
            '→ Export Workouts, and save the file.',
          ),
          const SizedBox(height: HxSpace.x2),
          const Text('2. Choose that file here.'),
          const SizedBox(height: HxSpace.x4),
          FilledButton.icon(
            onPressed: () => _pick(context, ref),
            icon: const Icon(Icons.upload_file_rounded),
            label: const Text('Choose Hevy CSV file'),
          ),
        ],
      ),
      ImportBusy(:final message) => Row(
        children: [
          const SizedBox.square(
            dimension: 24,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
          const SizedBox(width: HxSpace.x4),
          Expanded(child: Text(message)),
        ],
      ),
      ImportReady(:final preview) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            preview.newWorkouts == 0
                ? 'Nothing new to import'
                : '${preview.newWorkouts} workouts · ${preview.newSets} sets',
            style: theme.textTheme.titleMedium,
          ),
          if (preview.firstWorkout case final first?) ...[
            const SizedBox(height: HxSpace.x1),
            Text(_range(first, preview.lastWorkout ?? first)),
          ],
          if (preview.alreadyImported > 0)
            Text('${preview.alreadyImported} already imported, skipped.'),
          if (preview.overlapping > 0)
            Text(
              '${preview.overlapping} overlap a workout you logged in '
              'Herculex, skipped.',
            ),
          if (preview.replacedSummaries > 0)
            Text(
              preview.replacedSummaries == 1
                  ? '1 health summary matches one of these workouts. '
                        'You choose what happens to it before anything is '
                        'imported.'
                  : '${preview.replacedSummaries} health summaries match '
                        'these workouts. You choose what happens to each '
                        'before anything is imported.',
            ),
          const SizedBox(height: HxSpace.x4),
          if (preview.newWorkouts > 0)
            FilledButton(
              onPressed: () => _confirm(context, ref, preview),
              child: Text('Import ${preview.newWorkouts} workouts'),
            ),
          TextButton(onPressed: controller.reset, child: const Text('Cancel')),
        ],
      ),
      ImportDone(:final entry) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            entry.workouts == 0
                ? 'Nothing new was imported.'
                : 'Imported ${entry.workouts} workouts '
                      '(${entry.sets} sets).',
            style: theme.textTheme.titleMedium,
          ),
          if (entry.createdExercises.isNotEmpty) ...[
            const SizedBox(height: HxSpace.x2),
            Text(
              'Added as custom exercises, because Herculex has no exact '
              'match: ${entry.createdExercises.join(', ')}.',
            ),
          ],
          const SizedBox(height: HxSpace.x4),
          FilledButton(onPressed: controller.reset, child: const Text('Done')),
        ],
      ),
      ImportFailed(:final message) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(message, style: TextStyle(color: theme.colorScheme.error)),
          const SizedBox(height: HxSpace.x4),
          FilledButton(
            onPressed: () => _pick(context, ref),
            child: const Text('Choose another file'),
          ),
        ],
      ),
    };
  }

  /// Health summaries this import would replace are reviewed first, and
  /// closing the review leaves everything as it was.
  Future<void> _confirm(
    BuildContext context,
    WidgetRef ref,
    ImportPreview preview,
  ) async {
    final controller = ref.read(workoutImportControllerProvider.notifier);
    if (preview.replacePairs.isEmpty) {
      await controller.confirm();
      return;
    }
    final choices = await showReplaceReview(context, preview.replacePairs);
    if (choices == null) return;
    await controller.confirm(choices: choices);
  }

  static String _range(DateTime first, DateTime last) {
    final format = DateFormat.yMMMd();
    return '${format.format(first)} – ${format.format(last)}';
  }

  Future<void> _pick(BuildContext context, WidgetRef ref) async {
    final controller = ref.read(workoutImportControllerProvider.notifier);
    final XFile? file;
    try {
      file = await openFile(acceptedTypeGroups: const [_csvFiles]);
    } on Exception catch (e) {
      controller.fail('Could not open the file picker. ($e)');
      return;
    }
    if (file == null) return;
    final String text;
    try {
      text = await file.readAsString();
    } on Exception {
      controller.fail('Could not read that file. Is it the CSV from Hevy?');
      return;
    }
    await controller.readHevyExport(text);
  }
}
