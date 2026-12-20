import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/features/workouts/presentation/widgets/workout_option_sections.dart';

/// Settings → Workouts: the options of the in-workout sheet, reachable
/// without a workout running, plus the sounds, effort and week options that
/// only live here.
class WorkoutSettingsView extends StatelessWidget {
  const WorkoutSettingsView({super.key});

  @override
  Widget build(BuildContext context) {
    return const HxScreenShell(
      title: 'Workouts',
      titleIcon: Icons.fitness_center_rounded,
      children: [WorkoutOptionSections(), SizedBox(height: 24)],
    );
  }
}
