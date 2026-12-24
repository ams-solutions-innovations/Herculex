import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/design_system/theme/haptics.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/workout_report/domain/effort_rating.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';

/// "How hard was it?": ten segments, tap or drag to rate, tap the same one (or
/// Clear) to take the rating back. Saves as soon as the finger lifts, so it is
/// one gesture after Finish and the same one from workout history.
class WorkoutEffortCard extends ConsumerStatefulWidget {
  const WorkoutEffortCard({super.key, required this.sessionId});

  final int sessionId;

  @override
  ConsumerState<WorkoutEffortCard> createState() => _WorkoutEffortCardState();
}

class _WorkoutEffortCardState extends ConsumerState<WorkoutEffortCard> {
  /// What the finger is on right now; null when not dragging.
  int? _dragging;

  int _segmentAt(double dx, double width) =>
      (dx / width * maxEffort).floor().clamp(0, maxEffort - 1) + 1;

  Future<void> _save(int? effort) => ref
      .read(workoutsRepositoryProvider)
      .setSessionEffort(widget.sessionId, effort);

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final saved = ref
        .watch(workoutSessionProvider(widget.sessionId))
        .valueOrNull
        ?.sessionRpe;
    final shown = _dragging ?? normalizeEffort(saved);
    final theme = Theme.of(context);

    return Container(
      key: const ValueKey('workout-effort-card'),
      padding: const EdgeInsets.fromLTRB(
        HxSpace.x4,
        HxSpace.x3,
        HxSpace.x4,
        HxSpace.x3,
      ),
      decoration: BoxDecoration(
        color: hx.surfaceContainerLowest,
        borderRadius: HxRadius.lgAll,
        border: Border.all(color: hx.outlineVariant.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Effort',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Flexible(
                child: Text(
                  shown == null
                      ? 'How hard was it?'
                      : '$shown/$maxEffort · ${effortLabel(shown)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: shown == null ? hx.secondary : _tone(hx, shown),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: HxSpace.x3),
          _bar(context, shown, saved),
          if (saved != null)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => _save(null),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  foregroundColor: hx.secondary,
                ),
                child: const Text('Clear'),
              ),
            ),
        ],
      ),
    );
  }

  Widget _bar(BuildContext context, int? shown, int? saved) {
    final hx = context.hx;
    final animate = HxMotion.scaled(context, HxMotion.fast);
    return Semantics(
      slider: true,
      label: 'Effort',
      value: shown == null ? 'Not rated' : '$shown of $maxEffort',
      increasedValue: '${((shown ?? 0) + 1).clamp(minEffort, maxEffort)}',
      decreasedValue: '${((shown ?? 2) - 1).clamp(minEffort, maxEffort)}',
      onIncrease: () => _save(((shown ?? 0) + 1).clamp(minEffort, maxEffort)),
      onDecrease: () => _save(((shown ?? 2) - 1).clamp(minEffort, maxEffort)),
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, box) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) {
              final tapped = _segmentAt(d.localPosition.dx, box.maxWidth);
              Haptics.selection();
              _save(tapped == saved ? null : tapped);
            },
            onHorizontalDragStart: (d) => setState(
              () => _dragging = _segmentAt(d.localPosition.dx, box.maxWidth),
            ),
            onHorizontalDragUpdate: (d) {
              final next = _segmentAt(d.localPosition.dx, box.maxWidth);
              if (next == _dragging) return;
              Haptics.selection();
              setState(() => _dragging = next);
            },
            onHorizontalDragEnd: (_) {
              final chosen = _dragging;
              setState(() => _dragging = null);
              if (chosen != null) _save(chosen);
            },
            onHorizontalDragCancel: () => setState(() => _dragging = null),
            child: SizedBox(
              height: 40,
              child: Row(
                children: [
                  for (var i = 1; i <= maxEffort; i++) ...[
                    if (i > 1) const SizedBox(width: 3),
                    Expanded(
                      child: AnimatedContainer(
                        key: ValueKey('effort-segment-$i'),
                        duration: animate,
                        curve: HxMotion.standard,
                        decoration: BoxDecoration(
                          color: shown != null && i <= shown
                              ? _tone(hx, i)
                              : hx.outlineVariant.withValues(alpha: 0.28),
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Brand colour at an easy effort, warming to red at all-out.
  Color _tone(HxColors hx, int effort) => Color.lerp(
    hx.primary,
    context.hxSwap(const Color(0xFFFF453A), (hx) => hx.danger),
    (effort - minEffort) / (maxEffort - minEffort),
  )!;
}
