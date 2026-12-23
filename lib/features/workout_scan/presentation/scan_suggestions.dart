import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/workout_scan/application/workout_scan_controller.dart';
import 'package:herculex/features/workouts/presentation/sheets/exercise_picker_sheet.dart';

/// Ways to say a pasted exercise is one already in the library. Doing nothing
/// creates a new one.
class ScanSuggestions extends ConsumerWidget {
  const ScanSuggestions({
    super.key,
    required this.index,
    required this.suggestions,
    required this.enabled,
  });

  /// The exercise's place in the draft.
  final int index;
  final List<String> suggestions;
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(workoutScanControllerProvider.notifier);
    return Wrap(
      spacing: HxSpace.x2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final name in suggestions)
          ActionChip(
            label: Text(name),
            onPressed: enabled
                ? () => controller.useExercise(index, name)
                : null,
          ),
        TextButton(
          onPressed: enabled
              ? () async {
                  final picks = await ExercisePickerSheet.show(context);
                  if (picks == null) return;
                  await controller.useExercise(
                    index,
                    picks.first.exercise.name,
                  );
                }
              : null,
          child: const Text('Choose another'),
        ),
      ],
    );
  }
}
