import 'package:flutter/material.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

/// The colour a thing has on the workout page: the tile it sits on in a tinted
/// design, and the accent that marks it everywhere else.
typedef HistoryColour = ({Color fill, Color accent});

HistoryColour historyColour(
  BuildContext context,
  HxBlock block,
  Color accent,
) => (
  fill:
      context.hxBlock(block) ??
      Color.alphaBlend(
        accent.withValues(alpha: context.hx.isDark ? 0.2 : 0.14),
        context.hx.surfaceContainerLowest,
      ),
  accent: accent,
);

const _push = {'Chest', 'Front Delts', 'Side Delts', 'Shoulders', 'Triceps'};
const _pull = {'Back', 'Lats', 'Traps', 'Rear Delts', 'Biceps', 'Forearms'};
const _legs = {
  'Quads',
  'Hamstrings',
  'Glutes',
  'Calves',
  'Adductors',
  'Abductors',
};

/// Push, pull, legs and everything else each keep one colour.
HistoryColour muscleColour(BuildContext context, String muscle) {
  final hx = context.hx;
  if (_push.contains(muscle)) {
    return historyColour(context, HxBlock.training, hx.domainTraining);
  }
  if (_pull.contains(muscle)) {
    return historyColour(context, HxBlock.body, hx.domainFasting);
  }
  if (_legs.contains(muscle)) {
    return historyColour(context, HxBlock.food, hx.domainNutrition);
  }
  return historyColour(context, HxBlock.sand, hx.warning);
}
