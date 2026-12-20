import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/workout_scan/application/workout_scan_controller.dart';
import 'package:herculex/features/workout_scan/presentation/scan_photos_panel.dart';
import 'package:herculex/features/workout_scan/presentation/scan_review_panel.dart';

/// Workouts → Templates → Photos: pick screenshots of a routine, check what
/// Herculex AI read from them, then save a template or log the workout.
/// Nothing is saved before the user chooses.
class WorkoutScanView extends ConsumerWidget {
  const WorkoutScanView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(workoutScanControllerProvider);
    return HxScreenShell(
      title: 'Workout from photos',
      titleIcon: Icons.photo_library_outlined,
      children: [
        const SizedBox(height: HxSpace.x4),
        switch (state) {
          ScanPicking(:final images) => ScanPhotosPanel(images: images),
          ScanFailed(:final images, :final message) => ScanPhotosPanel(
            images: images,
            error: message,
          ),
          ScanReading(:final images) => _Reading(count: images.length),
          final ScanReview review => ScanReviewPanel(review: review),
          final ScanDone done => _Done(done: done),
        },
        const SizedBox(height: HxSpace.x8),
      ],
    );
  }
}

class _Reading extends StatelessWidget {
  const _Reading({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return HxCard(
      child: Row(
        children: [
          const SizedBox.square(
            dimension: 24,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
          const SizedBox(width: HxSpace.x4),
          Expanded(
            child: Text(
              count == 1
                  ? 'Reading your screenshot…'
                  : 'Reading your $count screenshots…',
            ),
          ),
        ],
      ),
    );
  }
}

class _Done extends ConsumerWidget {
  const _Done({required this.done});

  final ScanDone done;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return HxCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(done.headline, style: theme.textTheme.titleMedium),
          if (done.detail case final detail?) ...[
            const SizedBox(height: HxSpace.x2),
            Text(detail, style: theme.textTheme.bodyMedium),
          ],
          const SizedBox(height: HxSpace.x4),
          FilledButton(
            onPressed: () => context.pop(),
            child: const Text('Done'),
          ),
          TextButton(
            onPressed: ref.read(workoutScanControllerProvider.notifier).reset,
            child: const Text('Scan another workout'),
          ),
        ],
      ),
    );
  }
}
