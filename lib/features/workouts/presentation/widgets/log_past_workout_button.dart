import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/router/routes.dart';

/// The way into the past-workout form from Train → Sessions.
class LogPastWorkoutButton extends StatelessWidget {
  const LogPastWorkoutButton({super.key});

  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: () => context.push(AppRoutes.logWorkout),
    icon: const Icon(Icons.history_rounded, size: 18),
    label: const Text('Log past workout'),
  );
}
