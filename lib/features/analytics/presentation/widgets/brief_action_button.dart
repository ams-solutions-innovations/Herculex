import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/analytics/application/daily_brief_actions.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_models.dart';
import 'package:herculex/features/analytics/presentation/sheets/swap_day_sheet.dart';
import 'package:herculex/features/analytics/presentation/widgets/apply_lighter_button.dart';
import 'package:herculex/features/shell/main_scaffold.dart';

/// The one button an insight comes with: it does the thing.
class BriefActionButton extends ConsumerStatefulWidget {
  const BriefActionButton({super.key, required this.action});

  final BriefAction action;

  @override
  ConsumerState<BriefActionButton> createState() => _BriefActionButtonState();
}

class _BriefActionButtonState extends ConsumerState<BriefActionButton> {
  bool _busy = false;

  Future<void> _run() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _perform(widget.action);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _perform(BriefAction action) async {
    // Taken before any wait: the page may rebuild without this button.
    final notices = AppNotice.of(context);
    final router = GoRouter.of(context);
    void openTab(MainTab tab) {
      ref.read(mainTabIndexProvider.notifier).state = tab.index;
      router.go(AppRoutes.app);
    }

    switch (action) {
      case RemindBedtime():
        final set = await ref
            .read(dailyBriefActionsProvider)
            .setBedtimeReminder(action);
        notices.show(
          set ? 'Reminder set' : "Couldn't set the reminder",
          kind: set ? AppNoticeKind.success : AppNoticeKind.error,
        );
      case SwapToUpper(:final plan):
        final actions = ref.read(dailyBriefActionsProvider);
        final confirmed = await showSwapDaySheet(
          context,
          plan: plan,
          today: ref.read(clockProvider).now(),
        );
        if (!confirmed) return;
        final moved = await actions.applySwap(plan);
        notices.show(
          moved
              ? 'Upper day is on today'
              : 'Your plan changed in the meantime. Nothing was moved.',
          kind: moved ? AppNoticeKind.success : AppNoticeKind.error,
        );
      case OpenSleep():
        router.go(AppRoutes.sleep);
      case OpenFood(:final proteinToGoG):
        openTab(MainTab.food);
        if (proteinToGoG != null) {
          notices.show(
            '$proteinToGoG g of protein to go',
            kind: AppNoticeKind.info,
          );
        }
      case OpenTrain():
        openTab(MainTab.train);
      case OpenPlanned(:final scheduleId):
        await router.push(AppPaths.plannedWorkoutPreview(scheduleId));
      case ApplyLighter(:final fallback):
        // Drawn by ApplyLighterButton; only the fallback is a plain tap.
        await _perform(fallback);
      case OpenSession(:final sessionId):
        await router.push(AppPaths.workoutHistory(sessionId));
    }
  }

  @override
  Widget build(BuildContext context) => switch (widget.action) {
    final ApplyLighter lighter => ApplyLighterButton(
      action: lighter,
      fallback: BriefActionButton(action: lighter.fallback),
    ),
    // The tonal fill vanished into Sage's tinted tiles.
    _ => (context.hxLook.tintedCards ? FilledButton.new : FilledButton.tonal)(
      onPressed: _busy ? null : _run,
      child: Text(widget.action.label),
    ),
  };
}
