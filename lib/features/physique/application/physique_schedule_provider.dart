import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/features/nutrition/domain/diet_phase.dart';
import 'package:herculex/features/nutrition/domain/tdee_trend.dart';
import 'package:herculex/features/physique/application/physique_providers.dart';
import 'package:herculex/features/physique/domain/roadmap_schedule.dart';

DietPhase _phaseOf(String name) {
  for (final p in DietPhase.values) {
    if (p.name == name) return p;
  }
  return DietPhase.maintain;
}

/// The weigh-in the roadmap started from: the last one up to the day of
/// [start], or the first after it. Not the first ever logged, which can be
/// years and kilos away. [logs] are oldest first.
double? _weightAtStart(List<WeightLog> logs, DateTime start) {
  final nextDay = DateTime(start.year, start.month, start.day + 1);
  final before = logs.where((log) => log.date.isBefore(nextDay));
  return (before.lastOrNull ?? logs.firstOrNull)?.kg;
}

/// The roadmap of [goalId] on the calendar, with the weight each phase starts
/// and ends at. Null until the goal and its phases have loaded, or when there
/// are no phases. Derived only; nothing is written.
final physiqueRoadmapScheduleProvider = Provider.family<RoadmapSchedule?, int>((
  ref,
  goalId,
) {
  final goal = ref.watch(physiqueGoalProvider(goalId)).asData?.value;
  final rows = ref.watch(physiqueRoadmapPhasesProvider(goalId)).asData?.value;
  if (goal == null || rows == null || rows.isEmpty) return null;
  final logs = ref.watch(physiqueWeightLogsProvider).asData?.value ?? const [];
  final now = ref.watch(clockProvider).now();
  final proposal = goal.roadmapAcceptedAt == null;
  // A proposal has not started: it would begin today.
  final anchor = proposal ? now : goal.startedAt;
  final firstStart = proposal ? null : rows.first.startedAt;
  return RoadmapScheduleCalculator.build(
    phases: [
      for (final r in rows)
        SchedulePhaseInput(
          phase: _phaseOf(r.phaseType),
          plannedWeeks: r.plannedWeeks,
          targetWeightKg: r.targetWeightKg,
          targetBfPercent: r.targetBfPercent,
          status: proposal ? 'upcoming' : r.status,
          startedAt: r.startedAt,
          completedAt: r.completedAt,
        ),
    ],
    anchor: anchor,
    now: now,
    startWeightKg:
        goal.startWeightKg ?? _weightAtStart(logs, firstStart ?? anchor),
  );
});
