import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/nutrition/domain/diet_phase.dart';
import 'package:herculex/features/physique/domain/physique_roadmap.dart';
import 'package:herculex/features/physique/domain/physique_tuning.dart';
import 'package:herculex/features/physique/presentation/physique_text.dart';
import 'package:herculex/features/physique/presentation/widgets/phase_type_pill.dart';

final _moveUp = CustomSemanticsAction(label: 'Move up');
final _moveDown = CustomSemanticsAction(label: 'Move down');

String _tempoLabel(RoadmapPhaseDraft d) {
  switch (d.phase) {
    case DietPhase.maintain:
      return 'Hold your weight steady';
    case DietPhase.recomp:
      return 'Weight stays flat while body composition shifts';
    case DietPhase.cut:
    case DietPhase.bulk:
    case DietPhase.maingain:
      final rate = d.weeklyRateKg;
      return rate == null
          ? ''
          : 'About ${rate.abs().toStringAsFixed(1)} kg per week';
  }
}

/// One phase in the roadmap editor: drag, resize, remove, and its end weight.
class RoadmapPhaseRow extends StatelessWidget {
  const RoadmapPhaseRow({
    super.key,
    required this.index,
    required this.count,
    required this.draft,
    required this.endWeight,
    required this.onEditEnd,
    required this.onMove,
    required this.onResize,
    required this.onRemove,
  });

  final int index;
  final int count;
  final RoadmapPhaseDraft draft;

  /// Where the phase ends, as text; null without a current weight.
  final String? endWeight;

  /// Null for a phase that holds the weight.
  final VoidCallback? onEditEnd;
  final ValueChanged<int> onMove;
  final ValueChanged<int> onResize;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final tempo = _tempoLabel(draft);
    final weeks = draft.plannedWeeks;
    return Semantics(
      container: true,
      customSemanticsActions: {
        if (index > 0) _moveUp: () => onMove(-1),
        if (index < count - 1) _moveDown: () => onMove(1),
      },
      child: Padding(
        padding: const EdgeInsets.only(bottom: HxSpace.x3),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: hx.surfaceVariant,
            borderRadius: HxRadius.mdAll,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: HxSpace.x2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    ReorderableDragStartListener(
                      index: index,
                      child: SizedBox(
                        width: 48,
                        height: 48,
                        child: Icon(
                          Icons.drag_indicator_rounded,
                          color: hx.secondary,
                        ),
                      ),
                    ),
                    Icon(
                      PhaseTypeIcon.of(draft.phase),
                      size: 20,
                      color: hx.secondary,
                    ),
                    const SizedBox(width: HxSpace.x2),
                    Expanded(
                      child: Text(
                        draft.phase.label,
                        style: PhysiqueText.bodyStrong(
                          context,
                          color: hx.onSurface,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Remove phase',
                      constraints: const BoxConstraints.tightFor(
                        width: 48,
                        height: 48,
                      ),
                      onPressed: count > 1 ? onRemove : null,
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        color: count > 1 ? hx.secondary : hx.tertiary,
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 48, right: HxSpace.x3),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Fewer weeks',
                            constraints: const BoxConstraints.tightFor(
                              width: 48,
                              height: 48,
                            ),
                            onPressed: weeks > PhysiqueTuning.minPhaseWeeks
                                ? () => onResize(-1)
                                : null,
                            icon: const Icon(Icons.remove_rounded),
                          ),
                          Flexible(
                            child: Text(
                              '$weeks weeks',
                              textAlign: TextAlign.center,
                              style: PhysiqueText.bodyTabular(
                                context,
                                color: hx.onSurface,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'More weeks',
                            constraints: const BoxConstraints.tightFor(
                              width: 48,
                              height: 48,
                            ),
                            onPressed: weeks < PhysiqueTuning.maxPhaseWeeks
                                ? () => onResize(1)
                                : null,
                            icon: const Icon(Icons.add_rounded),
                          ),
                        ],
                      ),
                      if (endWeight != null && onEditEnd != null)
                        TextButton.icon(
                          onPressed: onEditEnd,
                          style: TextButton.styleFrom(
                            padding: EdgeInsets.zero,
                            minimumSize: const Size(48, 48),
                            alignment: Alignment.centerLeft,
                          ),
                          iconAlignment: IconAlignment.end,
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          label: Text('Ends at $endWeight'),
                        ),
                      if (tempo.isNotEmpty)
                        Text(
                          tempo,
                          style: PhysiqueText.label(
                            context,
                            color: hx.onSurfaceVariant,
                          ),
                        ),
                      if (draft.tempoCapped)
                        Text(
                          'Paced to a safe weekly rate',
                          style: PhysiqueText.label(
                            context,
                            color: hx.secondary,
                          ),
                        ),
                      const SizedBox(height: HxSpace.x2),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
