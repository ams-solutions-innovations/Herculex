import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/core/utils/units.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/workout_import/domain/imported_workout.dart';
import 'package:herculex/features/workout_scan/application/workout_scan_controller.dart';
import 'package:herculex/features/workout_scan/domain/scan_match.dart';
import 'package:herculex/features/workout_scan/domain/scanned_workout.dart';
import 'package:herculex/features/workout_scan/presentation/scan_exercise_sheet.dart';
import 'package:herculex/features/workout_scan/presentation/scan_suggestions.dart';
import 'package:herculex/features/workout_scan/presentation/scan_times_row.dart';
import 'package:intl/intl.dart';

/// Step two: what the AI read, to check and correct. Both buttons at the
/// bottom are the only ways anything gets saved.
class ScanReviewPanel extends ConsumerStatefulWidget {
  const ScanReviewPanel({super.key, required this.review});

  final ScanReview review;

  @override
  ConsumerState<ScanReviewPanel> createState() => _ScanReviewPanelState();
}

class _ScanReviewPanelState extends ConsumerState<ScanReviewPanel> {
  late final TextEditingController _title;

  /// When the workout finished, if the user picked a time. Null means now.
  DateTime? _endedAt;

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: widget.review.title);
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _pickTime() async {
    final now = ref.read(clockProvider).now();
    final day = await showDatePicker(
      context: context,
      initialDate: _endedAt ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: now,
    );
    if (day == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_endedAt ?? now),
    );
    if (time == null) return;
    final picked = DateTime(
      day.year,
      day.month,
      day.day,
      time.hour,
      time.minute,
    );
    // A workout that has not happened yet cannot be logged.
    setState(() => _endedAt = picked.isAfter(now) ? now : picked);
  }

  Future<void> _edit(int index) async {
    final edited = await showScanExerciseSheet(
      context,
      widget.review.draft.exercises[index],
    );
    if (edited == null) return;
    await ref
        .read(workoutScanControllerProvider.notifier)
        .editExercise(index, edited);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final review = widget.review;
    final draft = review.draft;
    final controller = ref.read(workoutScanControllerProvider.notifier);
    final weight = ref.watch(weightFormatProvider);
    final busy = review.busy;
    final fromText = review.source == ImportSource.text;
    final window = review.window;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          draft.isEmpty
              ? 'Nothing left to save.'
              : '${_plural(draft.exercises.length, 'exercise')} · '
                    '${_plural(draft.setCount, 'set')}. Check it against your '
                    '${_source(fromText, draft.readByAi)} Nothing is saved '
                    'until you choose below.',
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: HxSpace.x4),
        TextField(
          key: const ValueKey('scan-title'),
          controller: _title,
          enabled: !busy,
          onChanged: controller.setTitle,
          decoration: const InputDecoration(
            labelText: 'Name',
            hintText: 'Template name or workout title',
          ),
        ),
        const SizedBox(height: HxSpace.x3),
        for (var i = 0; i < draft.exercises.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: HxSpace.x2),
            child: _ExerciseCard(
              key: ValueKey('scan-exercise-$i'),
              exercise: draft.exercises[i],
              match: i < review.matches.length ? review.matches[i] : null,
              weight: weight,
              onEdit: busy ? null : () => _edit(i),
              onRemove: busy ? null : () => controller.removeExercise(i),
              suggestions:
                  fromText &&
                      (review.matches.elementAtOrNull(i)?.isNew ?? false)
                  ? ScanSuggestions(
                      index: i,
                      suggestions: review.matches[i].suggestions,
                      enabled: !busy,
                    )
                  : null,
            ),
          ),
        if (review.notice case final notice?) ...[
          const SizedBox(height: HxSpace.x2),
          Text(
            notice,
            key: const ValueKey('scan-notice'),
            style: TextStyle(color: theme.colorScheme.error),
          ),
        ],
        if (window != null) ...[
          const SizedBox(height: HxSpace.x2),
          ScanTimesRow(review: review, window: window),
        ],
        const SizedBox(height: HxSpace.x4),
        FilledButton(
          key: const ValueKey('scan-save-template'),
          onPressed: busy || draft.isEmpty ? null : controller.saveAsTemplate,
          child: const Text('Save as template'),
        ),
        const SizedBox(height: HxSpace.x2),
        OutlinedButton(
          key: const ValueKey('scan-log'),
          onPressed: busy || !draft.hasLoggableSets
              ? null
              : () => controller.logAsWorkout(endedAt: _endedAt),
          child: const Text('Log as workout'),
        ),
        if (window == null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const ValueKey('scan-when'),
              onPressed: busy ? null : _pickTime,
              icon: const Icon(Icons.schedule, size: 18),
              label: Text(
                _endedAt == null
                    ? 'Logged as finished now'
                    : 'Logged as finished ${DateFormat('d MMM, HH:mm').format(_endedAt!)}',
              ),
            ),
          ),
        TextButton(
          onPressed: busy ? null : controller.reset,
          child: const Text('Start over'),
        ),
        if (busy)
          const Padding(
            padding: EdgeInsets.only(top: HxSpace.x2),
            child: LinearProgressIndicator(),
          ),
      ],
    );
  }

  /// What to check the draft against, and whether the AI may have slipped.
  static String _source(bool fromText, bool readByAi) {
    if (!fromText) return 'screenshots: Herculex AI can misread a number.';
    return readByAi ? 'text: Herculex AI can misread a number.' : 'text.';
  }

  static String _plural(int n, String word) => '$n $word${n == 1 ? '' : 's'}';
}

class _ExerciseCard extends StatelessWidget {
  const _ExerciseCard({
    super.key,
    required this.exercise,
    required this.match,
    required this.weight,
    required this.onEdit,
    required this.onRemove,
    this.suggestions,
  });

  final Widget? suggestions;
  final ScannedExercise exercise;
  final ScanMatch? match;
  final WeightFormat weight;
  final VoidCallback? onEdit;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final existing = match?.existingName;
    return HxCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(exercise.name, style: theme.textTheme.titleSmall),
                const SizedBox(height: HxSpace.x1),
                if (match != null)
                  Text(
                    existing == null
                        ? 'New exercise: added to your library'
                        : existing == exercise.name
                        ? 'In your library'
                        : 'Matches $existing',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: existing == null
                          ? theme.colorScheme.tertiary
                          : theme.colorScheme.primary,
                    ),
                  ),
                const SizedBox(height: HxSpace.x2),
                Text(
                  exercise.sets.isEmpty
                      ? 'No sets read. A template gets 3 empty sets.'
                      : [
                          for (final set in exercise.sets)
                            describeScannedSet(set, weight),
                        ].join('   ·   '),
                  style: theme.textTheme.bodyMedium,
                ),
                if (exercise.notes case final notes?) ...[
                  const SizedBox(height: HxSpace.x1),
                  Text(notes, style: theme.textTheme.bodySmall),
                ],
                ?suggestions,
              ],
            ),
          ),
          IconButton(
            tooltip: 'Edit exercise',
            icon: const Icon(Icons.edit_outlined),
            onPressed: onEdit,
          ),
          IconButton(
            tooltip: 'Remove exercise',
            icon: const Icon(Icons.delete_outline),
            onPressed: onRemove,
          ),
        ],
      ),
    );
  }
}

/// "8 × 60 kg", "45 s", or "–" when nothing was read.
String describeScannedSet(ScannedSet set, WeightFormat weight) {
  final parts = <String>[
    if (set.reps != null) '${set.reps}',
    if (set.weightKg != null && set.weightKg! > 0) weight.format(set.weightKg!),
    if (set.durationSeconds != null) '${set.durationSeconds} s',
  ];
  if (parts.isEmpty) return '–';
  return set.reps != null && parts.length > 1
      ? '${parts.first} × ${parts.sublist(1).join(' ')}'
      : parts.join(' ');
}
