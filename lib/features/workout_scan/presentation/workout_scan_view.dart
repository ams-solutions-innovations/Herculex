import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/components/hx_doodle.dart';
import 'package:herculex/design_system/components/hx_living_doodle.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/workout_import/domain/imported_workout.dart';
import 'package:herculex/features/workout_scan/application/workout_scan_controller.dart';
import 'package:herculex/features/workout_scan/domain/scan_window.dart';
import 'package:herculex/features/workout_scan/presentation/scan_photos_panel.dart';
import 'package:herculex/features/workout_scan/presentation/scan_review_panel.dart';
import 'package:herculex/features/workout_scan/presentation/scan_text_panel.dart';

/// What a caller of the scan page asks for, passed as the route's `extra`.
class WorkoutScanArgs {
  const WorkoutScanArgs({this.window, this.startWithText = false});

  final ScanWindow? window;
  final bool startWithText;
}

/// Workouts → Templates → Photos or Paste: pick screenshots of a routine or
/// paste its text, check what was read, then save a template or log the
/// workout. Nothing is saved before the user chooses.
class WorkoutScanView extends ConsumerStatefulWidget {
  const WorkoutScanView({super.key, this.window, this.startWithText = false});

  /// The workout a pasted text is meant to fill. The page then reads text
  /// only, and pops with the id of the logged session.
  final ScanWindow? window;
  final bool startWithText;

  @override
  ConsumerState<WorkoutScanView> createState() => _WorkoutScanViewState();
}

class _WorkoutScanViewState extends ConsumerState<WorkoutScanView> {
  late bool _text = widget.startWithText || widget.window != null;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(workoutScanControllerProvider);
    if (widget.window != null) {
      ref.listen(workoutScanControllerProvider, (_, next) {
        // Filling a workout replaces it: the caller opens the new one.
        if (next is ScanDone && next.sessionId != null) {
          AppNotice.of(
            context,
          ).show('${next.headline}. Undo in Profile → Import workouts.');
          context.pop(next.sessionId);
        }
      });
    }
    final fromText = switch (state) {
      ScanReview(:final source) => source == ImportSource.text,
      _ => _text,
    };
    return HxScreenShell(
      title: fromText ? 'Workout from text' : 'Workout from photos',
      titleIcon: fromText ? Icons.content_paste : Icons.photo_library_outlined,
      children: [
        const SizedBox(height: HxSpace.x4),
        if (widget.window == null &&
            (state is ScanPicking || state is ScanFailed)) ...[
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: false, label: Text('Photos')),
              ButtonSegment(value: true, label: Text('Text')),
            ],
            selected: {_text},
            onSelectionChanged: (choice) =>
                setState(() => _text = choice.single),
          ),
          const SizedBox(height: HxSpace.x4),
        ],
        switch (state) {
          ScanPicking(:final images) =>
            _text
                ? ScanTextPanel(window: widget.window)
                : ScanPhotosPanel(images: images),
          ScanFailed(:final images, :final message, :final text) =>
            _text
                ? ScanTextPanel(
                    initialText: text ?? '',
                    error: text == null ? null : message,
                    window: widget.window,
                  )
                : ScanPhotosPanel(
                    images: images,
                    error: text == null ? message : null,
                  ),
          ScanReading(:final images, :final text) => _Reading(
            count: images.length,
            fromText: text != null,
          ),
          final ScanReview review => ScanReviewPanel(review: review),
          final ScanDone done => _Done(done: done),
        },
        const SizedBox(height: HxSpace.x8),
      ],
    );
  }
}

class _Reading extends StatelessWidget {
  const _Reading({required this.count, required this.fromText});

  final int count;
  final bool fromText;

  @override
  Widget build(BuildContext context) {
    final card = HxCard(
      child: Row(
        children: [
          const SizedBox.square(
            dimension: 24,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
          const SizedBox(width: HxSpace.x4),
          Expanded(
            child: Text(
              fromText
                  ? 'Reading your workout…'
                  : count == 1
                  ? 'Reading your screenshot…'
                  : 'Reading your $count screenshots…',
            ),
          ),
        ],
      ),
    );
    if (!context.hxLook.showsDoodles) return card;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Center(child: HxLivingDoodle(HxDoodleId.notebook, size: 112)),
        const SizedBox(height: HxSpace.x4),
        card,
      ],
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
