import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/workouts/application/routine_keep_providers.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/features/workouts/domain/routine_keep.dart';

/// Asks whether what this workout added belongs in its routine from now on.
/// Takes no space when there is nothing to ask.
class RoutineKeepCard extends ConsumerStatefulWidget {
  const RoutineKeepCard({
    super.key,
    required this.sessionId,
    this.padding = EdgeInsets.zero,
  });

  final int sessionId;

  /// Around the card, and gone with it.
  final EdgeInsets padding;

  @override
  ConsumerState<RoutineKeepCard> createState() => _RoutineKeepCardState();
}

class _RoutineKeepCardState extends ConsumerState<RoutineKeepCard> {
  bool _saving = false;

  /// What was just kept. Once set, the provider is no longer watched, so it
  /// is disposed and the next screen reads afresh instead of offering the
  /// same sets a second time.
  PendingRoutineKeep? _kept;

  Future<void> _keep(PendingRoutineKeep pending) async {
    setState(() => _saving = true);
    final notices = AppNotice.of(context);
    try {
      await ref
          .read(templatesRepositoryProvider)
          .keepSessionChanges(
            templateId: pending.templateId,
            keep: pending.keep,
          );
      if (mounted) setState(() => _kept = pending);
    } on Exception catch (e) {
      notices.show('Routine not changed. ($e)', kind: AppNoticeKind.error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pending =
        _kept ??
        ref.watch(pendingRoutineKeepProvider(widget.sessionId)).valueOrNull;
    if (pending == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final keep = pending.keep;
    String name(int id) => pending.names[id] ?? 'Exercise';
    final rows = [
      for (final MapEntry(key: id, value: count) in keep.extraSets.entries)
        (count == 1 ? '+1 set' : '+$count sets', name(id)),
      for (final added in keep.added) ('New', name(added.exerciseId)),
      for (final swap in keep.swapped) ('Swap', name(swap.to)),
    ];
    return Padding(
      padding: widget.padding,
      child: HxCard(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _kept != null
                  ? '${pending.templateName} updated'
                  : 'Keep in ${pending.templateName}?',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: HxSpace.x2),
            for (final (badge, exercise) in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    HxPill(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 2,
                      ),
                      child: Text(badge, style: theme.textTheme.labelSmall),
                    ),
                    const SizedBox(width: HxSpace.x2),
                    Expanded(child: Text(exercise)),
                  ],
                ),
              ),
            if (_kept == null) ...[
              const SizedBox(height: HxSpace.x3),
              HxDialogButton(
                // Quiet: Finish or Done below it stays the one green button.
                tone: HxDialogTone.quiet,
                label: 'Keep in routine',
                icon: Icons.playlist_add_check_rounded,
                busy: _saving,
                onPressed: _saving ? null : () => _keep(pending),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
