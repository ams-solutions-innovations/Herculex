import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/features/workouts/data/merged_exercises.dart';

/// Own exercises folded into a catalogue one. Invalidated after each change.
final mergedExercisesProvider = Provider<MergedExercises>(
  (ref) => MergedExercises.read(ref.watch(sharedPreferencesProvider)),
);
