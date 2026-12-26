import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/components/weight_entry_dialog.dart';
import 'package:herculex/features/workouts/application/own_one_rep_max_provider.dart';
import 'package:herculex/features/workouts/domain/exercise_progress.dart';
import 'package:herculex/features/workouts/presentation/widgets/exercise_progress_format.dart';

/// Lets the member type their real 1RM, and says where the app's own number
/// comes from.
Future<void> editOwnOneRepMax(
  BuildContext context,
  WidgetRef ref, {
  required ExerciseCatalogData exercise,
  required ExerciseRecord? best,
  required ExerciseProgressFormat format,
}) async {
  final notifier = ref.read(ownOneRepMaxesProvider.notifier);
  final own = ref.read(ownOneRepMaxesProvider).of(exercise);
  final entry = await WeightEntryDialog.show(
    context,
    title: 'Your 1RM',
    message: _message(exercise, best, format),
    format: format.weight,
    initialKg: own ?? best?.value,
    removeLabel: own == null ? null : 'Use the estimate',
  );
  if (entry == null) return;
  await notifier.set(exercise, entry.kg);
}

String _message(
  ExerciseCatalogData exercise,
  ExerciseRecord? best,
  ExerciseProgressFormat format,
) {
  final set = best?.set;
  return [
    'The most you can lift once.',
    if (exercise.supportsWeightedBodyweight)
      'Count only the weight you add to your body.',
    if (best != null && set != null)
      'The app estimates ${format.measuredText(best.value)} from your set of '
          '${format.set(set)} on ${ExerciseProgressFormat.shortDate(best.date)}.',
    'Planned weights that are a percentage of your 1RM will use your number.',
  ].join(' ');
}
