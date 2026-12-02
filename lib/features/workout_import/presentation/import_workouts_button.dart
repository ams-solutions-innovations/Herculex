import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/router/routes.dart';

/// "Import from Hevy" on the Sessions tab: in the empty state, where someone
/// switching apps lands first, and above the list.
class ImportWorkoutsButton extends StatelessWidget {
  const ImportWorkoutsButton({super.key});

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: () => context.push(AppRoutes.workoutImport),
      icon: const Icon(Icons.move_to_inbox_rounded, size: 18),
      label: const Text('Import from Hevy'),
    );
  }
}
