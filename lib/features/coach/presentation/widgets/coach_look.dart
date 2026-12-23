import 'package:flutter/material.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/coach/domain/coach_item.dart';

/// The name and colour a coach item wears.
(String, Color) coachLook(BuildContext context, CoachItem item) {
  final hx = context.hx;
  if (item.kind == CoachKind.win) return ('Good news', hx.success);
  return switch (item.domain) {
    CoachDomain.sleep => ('Sleep', hx.domainRecovery),
    CoachDomain.food => ('Food', hx.domainNutrition),
    CoachDomain.training => ('Training', hx.domainTraining),
    CoachDomain.body => ('Body', hx.primary),
    CoachDomain.labs => ('Labs', hx.primary),
  };
}

/// The tile a coach item sits on: the area of its subject.
HxBlock coachBlock(CoachDomain domain) => switch (domain) {
  CoachDomain.sleep => HxBlock.sleep,
  CoachDomain.food => HxBlock.food,
  CoachDomain.training => HxBlock.training,
  CoachDomain.body => HxBlock.body,
  CoachDomain.labs => HxBlock.sand,
};
