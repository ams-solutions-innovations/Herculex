import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:herculex/core/utils/units.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/physique/domain/physique_tempo_policy.dart';
import 'package:herculex/features/physique/presentation/physique_text.dart';
import 'package:herculex/features/physique/presentation/roadmap_format.dart';
import 'package:intl/intl.dart';

/// The three things a member decides about a roadmap: where it starts, where
/// it ends and how fast. What that comes to stands under them.
class RoadmapPlanCard extends StatelessWidget {
  const RoadmapPlanCard({
    super.key,
    required this.startKg,
    required this.goalKg,
    required this.pace,
    required this.weeklyKg,
    required this.weeks,
    this.weeksBehind = 0,
    required this.endsOn,
    required this.isCut,
    required this.format,
    required this.onEditStart,
    required this.onEditGoal,
    required this.onPace,
  });

  final double startKg;

  /// Null while no phase moves the weight; then there is no pace either.
  final double? goalKg;
  final RoadmapPace pace;
  final double? weeklyKg;
  final int weeks;

  /// How many of [weeks] have already passed.
  final int weeksBehind;
  final DateTime endsOn;
  final bool isCut;
  final WeightFormat format;
  final VoidCallback onEditStart;
  final VoidCallback onEditGoal;
  final ValueChanged<RoadmapPace> onPace;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final goal = goalKg;
    final weekly = weeklyKg;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: _WeightTile(
                key: const Key('plan-start'),
                label: 'Start',
                value: format.format(startKg),
                onTap: onEditStart,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: HxSpace.x2),
              child: ExcludeSemantics(
                child: Icon(
                  Icons.arrow_forward_rounded,
                  size: 20,
                  color: hx.secondary,
                ),
              ),
            ),
            Expanded(
              child: _WeightTile(
                key: const Key('plan-goal'),
                label: 'Goal',
                value: goal == null ? 'Set a weight' : format.format(goal),
                onTap: onEditGoal,
              ),
            ),
          ],
        ),
        if (goal != null) ...[
          const SizedBox(height: HxSpace.x3),
          SegmentedButton<RoadmapPace>(
            showSelectedIcon: false,
            segments: [
              for (final p in RoadmapPace.values)
                ButtonSegment(value: p, label: Text(p.label)),
            ],
            selected: {pace},
            onSelectionChanged: (s) => onPace(s.first),
          ),
          const SizedBox(height: HxSpace.x2),
          Text(
            [
              if (weekly != null) roadmapWeekly(weekly, format),
              if (weeksBehind > 0)
                '${math.max(0, weeks - weeksBehind)} weeks left'
              else
                '$weeks weeks',
              'until ${DateFormat('MMM d, y').format(endsOn)}',
            ].join(' · '),
            key: const Key('plan-summary'),
            style: PhysiqueText.bodyStrong(context, color: hx.onSurface),
          ),
          if (isCut && pace == RoadmapPace.fast)
            Text(
              'Fast is harder to keep up, and you may lose some muscle.',
              style: PhysiqueText.label(context, color: hx.onSurfaceVariant),
            ),
        ],
      ],
    );
  }
}

class _WeightTile extends StatelessWidget {
  const _WeightTile({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    return Semantics(
      button: true,
      child: Material(
        color: hx.surfaceVariant,
        borderRadius: HxRadius.mdAll,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(HxSpace.x3),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        style: PhysiqueText.label(
                          context,
                          color: hx.onSurfaceVariant,
                        ),
                      ),
                    ),
                    Icon(Icons.edit_outlined, size: 16, color: hx.primaryText),
                  ],
                ),
                const SizedBox(height: HxSpace.x1),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    value,
                    style: PhysiqueText.bodyStrong(
                      context,
                      color: hx.onSurface,
                    ).copyWith(fontSize: 20),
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
