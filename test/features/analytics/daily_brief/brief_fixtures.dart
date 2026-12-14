// Inputs for the daily brief: a full day, and the pieces to take away.

import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_inputs.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_regions.dart';
import 'package:herculex/features/programs/domain/day_swap_planner.dart';
import 'package:herculex/features/programs/domain/session_focus.dart';

/// A Monday morning.
final now = DateTime(2026, 12, 14, 8);
final today = now.dateOnly;

DateTime ago(int days) => today.addDays(-days);

DayValue day(int daysAgo, double value) => (date: ago(daysAgo), value: value);

/// Every muscle at [fresh], with [tired] on top.
Map<String, int> muscles(Map<String, int> tired, {int fresh = 100}) => {
  for (final region in BodyRegion.values)
    for (final m in region.muscles) m: fresh,
  ...tired,
};

final sleep = BriefSleep(
  needHours: 8,
  debtHours: 1.8,
  lastNightHours: 6.2,
  nights: [for (var i = 0; i < 28; i++) day(i, i < 7 ? 6.4 : 7.1)],
  bedBy: DateTime(2026, 12, 14, 22, 45),
  bedtimes: [for (var i = 1; i < 8; i++) DateTime(2026, 12, 14 - i, 23, 10)],
  lastDeepMin: 54,
  usualDeepMin: 80,
);

final recovery = BriefRecovery(
  scores: muscles({'Quads': 30, 'Hamstrings': 50, 'Glutes': 60}),
  tomorrow: muscles({'Quads': 60, 'Hamstrings': 75, 'Glutes': 80}),
);

final food = BriefFood(
  proteinTargetG: 160,
  days: [
    (date: ago(0), proteinG: 38),
    (date: ago(1), proteinG: 96),
    for (var i = 2; i < 21; i++) (date: ago(i), proteinG: 150),
  ],
);

SessionMove _move(int id, String title, int from, int to) => SessionMove(
  id: id,
  title: title,
  from: today.addDays(from),
  to: today.addDays(to),
);

final swap = DaySwapPlan(
  moves: [
    _move(3, 'Upper', 2, 0),
    _move(1, 'Legs', 0, 1),
    _move(2, 'Pull', 1, 2),
  ],
);

final training = BriefTraining(
  today: const BriefSession(
    scheduleId: 1,
    title: 'Legs',
    focus: SessionFocus.lower,
  ),
  hasPlan: true,
  swap: swap,
  nextDays: [
    (date: today, title: 'Legs'),
    (date: today.addDays(1), title: 'Pull'),
    (date: today.addDays(2), title: 'Upper'),
  ],
);

/// Coming down about half a kilo a week toward 78.
final weight = BriefWeight(
  goalKg: 78,
  logs: [for (var i = 56; i >= 0; i -= 2) day(i, 80 + i * 0.07)],
);

final bench = BriefLift(
  exerciseId: 1,
  name: 'Bench Press',
  points: [for (var w = 7; w >= 0; w--) day(w * 7, 100 - w * 1.2)],
);

final squat = BriefLift(
  exerciseId: 2,
  name: 'Squat',
  points: [for (var w = 7; w >= 0; w--) day(w * 7, 140)],
);

final restingHr = [for (var i = 27; i >= 0; i--) day(i, 56 + i * 0.2)];

DailyBriefInputs fullDay({
  DateTime? at,
  BriefSleep? sleepData,
  BriefFood? foodData,
  BriefTraining? trainingData,
}) => DailyBriefInputs(
  now: at ?? now,
  sleep: sleepData ?? sleep,
  recovery: recovery,
  food: foodData ?? food,
  training: trainingData ?? training,
  weight: weight,
  lifts: [bench, squat],
  restingHr: restingHr,
);
