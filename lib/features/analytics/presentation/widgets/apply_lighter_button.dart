import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_models.dart';
import 'package:herculex/features/programs/application/lighter_session.dart';
import 'package:herculex/features/programs/domain/recovery_adjustment.dart';
import 'package:herculex/features/programs/presentation/sheets/lighter_session_flow.dart';

/// The button of a "go easier" call. For a planned program session that has
/// not started it does what the Sleep page's Apply does: one confirm sheet with
/// the real sets before and after, then one undoable change to today only.
/// Anything else (no program, already started) keeps the plain "Open workout".
class ApplyLighterButton extends ConsumerStatefulWidget {
  const ApplyLighterButton({
    super.key,
    required this.action,
    required this.fallback,
  });

  final ApplyLighter action;

  /// Drawn instead when the session cannot be changed.
  final Widget fallback;

  @override
  ConsumerState<ApplyLighterButton> createState() => _ApplyLighterButtonState();
}

class _ApplyLighterButtonState extends ConsumerState<ApplyLighterButton> {
  bool _busy = false;

  Future<void> _run(Future<bool> Function() step) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await step();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final action = widget.action;
    final async = ref.watch(lighterSessionStateProvider(action.scheduleId));
    // The tonal fill vanished into Sage's tinted tiles.
    final button = context.hxLook.tintedCards
        ? FilledButton.new
        : FilledButton.tonal;

    // The same button, waiting, so the label does not change under a finger.
    if (async.isLoading && !async.hasValue) {
      return button(onPressed: null, child: Text(action.label));
    }
    final RecoveryAdjustmentState? state = async.valueOrNull;
    if (state == null || (!state.canAdjust && !state.isApplied)) {
      return widget.fallback;
    }
    if (state.isApplied) {
      return button(
        onPressed: _busy
            ? null
            : () => _run(() => undoLighterSession(context, ref, state: state)),
        child: const Text('Undo lighter session'),
      );
    }
    return button(
      onPressed: _busy
          ? null
          : () => _run(
              () => offerLighterSession(
                context,
                ref,
                state: state,
                volumeFactor: action.volumeFactor,
                reason: action.reason,
              ),
            ),
      child: Text(action.label),
    );
  }
}
