import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/design_system/theme/haptics.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/programs/data/weekly_adaptation_repository.dart';
import 'package:herculex/features/programs/domain/recovery_adjustment.dart';
import 'package:herculex/features/sleep/application/sleep_apply_to_workout.dart';
import 'package:herculex/features/sleep/domain/sleep_weightlifting_impact.dart';
import 'package:herculex/features/sleep/presentation/sheets/sleep_apply_sheet.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_sets_swap.dart';

/// Today's session under the training suggestion, with a button that makes the
/// suggestion real: "Apply" trims the sets after a confirmation, "Undo" puts
/// them back. Hidden when there is nothing to change.
class SleepApplyToWorkout extends ConsumerStatefulWidget {
  const SleepApplyToWorkout({super.key, required this.impact});

  final SleepWeightliftingImpact impact;

  @override
  ConsumerState<SleepApplyToWorkout> createState() =>
      _SleepApplyToWorkoutState();
}

class _SleepApplyToWorkoutState extends ConsumerState<SleepApplyToWorkout> {
  /// The count the card showed before its last change, so the swap can play
  /// from it. Equal to the current count when nothing has changed.
  int? _from;
  bool _busy = false;

  Future<void> _apply(RecoveryAdjustmentState state) async {
    if (_busy) return;
    setState(() => _busy = true);
    final notices = AppNotice.of(context);
    try {
      final controller = ref.read(sleepApplyControllerProvider);
      final preview = await controller.preview(widget.impact, state);
      if (!mounted) return;
      if (preview == null) {
        notices.show(
          "Nothing to trim in today's session.",
          kind: AppNoticeKind.info,
        );
        return;
      }
      final done = await SleepApplySheet.show(
        context,
        preview: preview,
        onConfirm: () => controller.apply(preview),
      );
      if (done) Haptics.medium();
    } on Object {
      notices.show(
        'Could not change today. Please try again.',
        kind: AppNoticeKind.error,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _undo(RecoveryAdjustmentState state) async {
    if (_busy || state.appliedProposalId == null) return;
    setState(() => _busy = true);
    final notices = AppNotice.of(context);
    try {
      await ref
          .read(sleepApplyControllerProvider)
          .undo(state.appliedProposalId!);
      Haptics.medium();
    } on AdaptationStaleException catch (e) {
      notices.show(e.toString(), kind: AppNoticeKind.error);
    } on Object {
      notices.show(
        'Could not undo this. Please try again.',
        kind: AppNoticeKind.error,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(sleepWorkoutAdjustmentProvider, (previous, next) {
      final was = previous?.valueOrNull?.workingSets;
      final now = next.valueOrNull?.workingSets;
      if (was != null && now != null && was != now) {
        setState(() => _from = was);
      }
    });

    final state = ref.watch(sleepWorkoutAdjustmentProvider).valueOrNull;
    if (state == null) return const SizedBox.shrink();
    // Nothing to offer, and nothing in force to take back.
    if (!state.isApplied &&
        !(widget.impact.offersLighterSession && state.canAdjust)) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final hx = context.hx;

    return Padding(
      padding: const EdgeInsets.only(top: HxSpace.x3),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  state.isApplied
                      ? '${state.sessionName} · lighter today'
                      : state.sessionName,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: state.isApplied
                        ? hx.domainRecovery
                        : hx.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SleepSetsSwap(
                  from: _from ?? state.workingSets,
                  to: state.workingSets,
                ),
              ],
            ),
          ),
          if (state.isApplied)
            TextButton(
              onPressed: _busy ? null : () => _undo(state),
              child: const Text('Undo'),
            )
          else
            FilledButton.tonal(
              onPressed: _busy ? null : () => _apply(state),
              child: const Text('Apply'),
            ),
        ],
      ),
    );
  }
}
