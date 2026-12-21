import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/design_system/components/hx_doodle/hx_doodle_id.dart';
import 'package:herculex/features/dashboard/application/dashboard_providers.dart';
import 'package:herculex/features/dashboard/application/home_greeting_providers.dart';
import 'package:herculex/features/dashboard/domain/home_greeting.dart';
import 'package:herculex/features/steps/application/steps_providers.dart';
import 'package:intl/intl.dart';

/// One of the four Today tiles on the Sage Home.
class HomeTile {
  const HomeTile({
    required this.doodle,
    required this.label,
    required this.value,
    required this.hint,
    required this.target,
  });

  final HxDoodleId doodle;
  final String label;
  final String value;
  final String hint;
  final HomeGreetingTarget target;
}

String _count(num n) => NumberFormat.decimalPattern('en_US').format(n.round());

/// Sleep, Training, Food, Steps: today's numbers, or what to do instead of a
/// blank. Never prints a zero for a source that has nothing.
final homeTilesProvider = Provider.autoDispose<List<HomeTile>>((ref) {
  final input = ref.watch(homeGreetingInputProvider);
  final remaining = ref.watch(remainingCaloriesProvider);
  final steps = ref.watch(todayStepsProvider).valueOrNull?.stepCount ?? 0;
  final goal = ref.watch(stepGoalProvider);

  final sleep = input.sleepMinutes;
  final planned = input.plannedWorkout;
  final foodLogged = remaining != null && remaining.food > 0;

  return [
    HomeTile(
      doodle: HxDoodleId.sleep,
      label: 'SLEEP',
      value: sleep == null ? 'Not logged' : homeSleepFigure(sleep),
      hint: sleep == null ? 'Tap to log' : 'last night',
      target: HomeGreetingTarget.sleep,
    ),
    HomeTile(
      doodle: HxDoodleId.squatDay,
      label: 'TRAINING',
      value: planned ?? (input.workoutDone ? 'Done' : 'Rest day'),
      hint: 'today',
      target: HomeGreetingTarget.workouts,
    ),
    HomeTile(
      doodle: HxDoodleId.meals,
      label: 'FOOD',
      value: !foodLogged
          ? 'Not logged'
          : remaining.remaining > 0
          ? _count(remaining.remaining)
          : 'Goal met',
      hint: !foodLogged
          ? 'Tap to log'
          : remaining.remaining > 0
          ? 'kcal left'
          : 'for today',
      target: HomeGreetingTarget.nutrition,
    ),
    HomeTile(
      doodle: HxDoodleId.steps,
      label: 'STEPS',
      value: steps > 0 ? _count(steps) : 'Not synced',
      hint: steps > 0 ? 'of ${_count(goal)}' : 'Tap to sync',
      target: HomeGreetingTarget.steps,
    ),
  ];
});
