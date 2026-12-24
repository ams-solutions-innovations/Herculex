import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/notifications/in_app_notification_controller.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/fasting/application/fasting_providers.dart';
import 'package:herculex/features/fasting/presentation/widgets/fast_time_tile.dart';
import 'package:herculex/features/gamification/application/gamification_providers.dart';

/// Confirm-and-end flow for the active fasting session, shared by the fasting
/// sheet and the dashboard card so "End Fast" is reachable from the home
/// screen without opening the sheet.
void confirmEndFast(BuildContext context, WidgetRef ref) {
  final sessionId = ref
      .read(fastingRepositoryProvider)
      .activeSession()
      .then(
        (session) => session?.id,
        onError: (Object error, StackTrace trace) {
          debugPrint('Could not read the active fast: $error\n$trace');
          return null;
        },
      );
  showDialog<void>(
    context: context,
    builder: (_) => _EndFastDialog(sessionId: sessionId),
  );
}

class _EndFastDialog extends ConsumerStatefulWidget {
  const _EndFastDialog({required this.sessionId});
  final Future<int?> sessionId;

  @override
  ConsumerState<_EndFastDialog> createState() => _EndFastDialogState();
}

class _EndFastDialogState extends ConsumerState<_EndFastDialog> {
  DateTime? _picked;
  String? _error;
  bool _busy = false;

  // The barrier can already have dismissed this route during the write.
  void _closeIfCurrent() {
    if (mounted && ModalRoute.of(context)?.isCurrent == true) {
      Navigator.pop(context);
    }
  }

  Future<void> _finish({required bool discard}) async {
    if (_busy) return;
    setState(() => _busy = true);
    final repo = ref.read(fastingRepositoryProvider);
    final scheduler = ref.read(fastingNotificationSchedulerProvider);
    final end = _picked ?? ref.read(clockProvider).now();
    final evaluator = ref.read(achievementEvaluatorProvider);
    final notifier = ref.read(inAppNotificationControllerProvider.notifier);
    try {
      final id = await widget.sessionId;
      if (id == null) {
        throw const FormatException('This fast is unavailable. Reopen it.');
      }
      if (discard) {
        if ((await repo.activeSession())?.id != id) {
          throw const FormatException('This fast has already ended.');
        }
        await repo.deleteSession(id);
        await scheduler.cancelFastingGoal();
        _closeIfCurrent();
        return;
      }

      final saved = await repo.updateSessionTimes(
        id,
        endedAt: end,
        finishActive: true,
      );
      // A rejected edit must leave the reminder armed. Cancel immediately on
      // success, before the one-shot history query for achievements.
      await scheduler.cancelFastingGoal();
      _closeIfCurrent();
      final history = await repo.history(limit: 51);
      final items = evaluator.evaluateFinishedFast(
        fastDuration: end.difference(saved.startedAt),
        pastSessions: history.where((s) => s.id != id).take(50).toList(),
        planName: 'Fasting Protocol',
        targetSeconds: saved.targetSeconds,
      );
      for (final item in items) {
        notifier.show(item);
      }
    } catch (error, trace) {
      if (error is! FormatException) {
        debugPrint('Could not finish the fast: $error\n$trace');
      }
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error is FormatException
            ? error.message
            : 'Could not finish this fast. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final theme = Theme.of(context);
    return AlertDialog(
      scrollable: true,
      backgroundColor: hx.surfaceContainerLowest,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: const Text("End Fast"),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FastTimeTile(
            label: 'Ended at',
            icon: Icons.schedule,
            time: _picked ?? ref.read(clockProvider).now(),
            onPicked: _busy
                ? null
                : (time) => setState(() {
                    _picked = time;
                    _error = null;
                  }),
          ),
          if (_error != null)
            Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          const SizedBox(height: HxSpace.x2),
          ListTile(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            tileColor: AppColors.primary.withValues(alpha: 0.12),
            leading: Icon(Icons.check_circle_outline, color: AppColors.primary),
            title: Text(
              "Save",
              style: TextStyle(
                color: AppColors.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
            subtitle: Text(
              "End fast and save session to history",
              style: theme.textTheme.bodySmall?.copyWith(color: hx.secondary),
            ),
            onTap: _busy ? null : () => _finish(discard: false),
          ),
          const SizedBox(height: 8),
          ListTile(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            tileColor: hx.surfaceContainer,
            leading: Icon(Icons.play_arrow_outlined, color: hx.onSurface),
            title: const Text(
              "Continue",
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Text(
              "Keep fast running",
              style: theme.textTheme.bodySmall?.copyWith(color: hx.secondary),
            ),
            onTap: _busy ? null : () => Navigator.pop(context),
          ),
          const SizedBox(height: 8),
          ListTile(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            tileColor: context
                .hxSwap(Colors.red, (hx) => hx.danger)
                .withValues(alpha: 0.1),
            leading: Icon(
              Icons.delete_outline,
              color: context.hxSwap(Colors.redAccent, (hx) => hx.danger),
            ),
            title: Text(
              "Discard",
              style: TextStyle(
                color: context.hxSwap(Colors.redAccent, (hx) => hx.danger),
                fontWeight: FontWeight.bold,
              ),
            ),
            subtitle: Text(
              "Delete session without saving",
              style: theme.textTheme.bodySmall?.copyWith(color: hx.secondary),
            ),
            onTap: _busy ? null : () => _finish(discard: true),
          ),
        ],
      ),
    );
  }
}
