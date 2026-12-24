/// What the daily brief is worked out from. Every block is optional: a source
/// that has nothing is null or empty, and what needs it is left out.
library;

import 'package:herculex/features/programs/domain/day_swap_planner.dart';
import 'package:herculex/features/programs/domain/session_focus.dart';
import 'package:herculex/features/sleep/domain/sleep_check_in.dart';

/// One value on one day.
typedef DayValue = ({DateTime date, double value});

/// The user's unit for bodyweight and load: what one kilogram is in it.
class BriefWeightUnit {
  const BriefWeightUnit({this.label = 'kg', this.perKg = 1});

  final String label;
  final double perKg;
}

class BriefSleep {
  const BriefSleep({
    required this.needHours,
    this.debtHours = 0,
    this.lastNightHours,
    this.nights = const [],
    this.scores = const [],
    this.bedBy,
    this.bedtimes = const [],
    this.lastDeepMin,
    this.usualDeepMin,
    this.mood,
    this.reminderSet = false,
  });

  final double needHours;
  final double debtHours;

  /// Null when last night was not recorded.
  final double? lastNightHours;

  /// Hours slept, one per recorded night.
  final List<DayValue> nights;

  /// The night's sleep score, where there is one.
  final List<DayValue> scores;

  /// Tonight's suggested bedtime. Null until the usual wake time is known.
  final DateTime? bedBy;

  /// When the user went to bed, one per night with a recorded time.
  final List<DateTime> bedtimes;

  final double? lastDeepMin;
  final double? usualDeepMin;

  /// How the user said last night felt.
  final SleepMood? mood;

  /// A reminder for tonight is already scheduled.
  final bool reminderSet;
}

class BriefRecovery {
  const BriefRecovery({
    required this.scores,
    required this.tomorrow,
    this.deloadSuggested = false,
  });

  /// Muscle → 0..100, now.
  final Map<String, int> scores;

  /// The same by tomorrow with no further training.
  final Map<String, int> tomorrow;
  final bool deloadSuggested;
}

/// One day with food logged.
typedef FoodDay = ({DateTime date, double proteinG});

class BriefFood {
  const BriefFood({required this.proteinTargetG, this.days = const []});

  final double proteinTargetG;

  /// Only days something was logged on, today included.
  final List<FoodDay> days;
}

/// Today's session, when one is scheduled.
class BriefSession {
  const BriefSession({
    required this.scheduleId,
    required this.title,
    required this.focus,
    this.isDone = false,
    this.isInProgress = false,
    this.completedSessionId,
  });

  final int scheduleId;
  final String title;
  final SessionFocus focus;
  final bool isDone;
  final bool isInProgress;
  final int? completedSessionId;
}

/// A day of the plan, for "what it means".
typedef PlanDay = ({DateTime date, String? title});

class BriefTraining {
  const BriefTraining({
    this.today,
    this.hasPlan = false,
    this.swap,
    this.swappedToday = false,
    this.nextDays = const [],
  });

  final BriefSession? today;

  /// A program is scheduling sessions, so an empty today is a rest day.
  final bool hasPlan;

  /// Set when the next upper day could be brought to today.
  final DaySwapPlan? swap;

  /// Today's session is one that was brought forward.
  final bool swappedToday;

  /// Today and the next days, for the story.
  final List<PlanDay> nextDays;
}

/// Estimated one-rep max of one lift, the best of each training day.
class BriefLift {
  const BriefLift({
    required this.exerciseId,
    required this.name,
    required this.points,
  });

  final int exerciseId;
  final String name;
  final List<DayValue> points;
}

class BriefWeight {
  const BriefWeight({this.logs = const [], this.goalKg});

  /// Weigh-ins, kg.
  final List<DayValue> logs;
  final double? goalKg;
}

class DailyBriefInputs {
  const DailyBriefInputs({
    required this.now,
    this.use24h = true,
    this.unit = const BriefWeightUnit(),
    this.sleep,
    this.recovery,
    this.food,
    this.training = const BriefTraining(),
    this.weight = const BriefWeight(),
    this.lifts = const [],
    this.restingHr = const [],
    this.setsByDay = const [],
    this.weekStory = false,
  });

  final DateTime now;
  final bool use24h;
  final BriefWeightUnit unit;
  final BriefSleep? sleep;
  final BriefRecovery? recovery;
  final BriefFood? food;
  final BriefTraining training;
  final BriefWeight weight;

  /// The lifts trained most, most first.
  final List<BriefLift> lifts;
  final List<DayValue> restingHr;

  /// Working sets per training day, the last two weeks.
  final List<DayValue> setsByDay;

  /// Whether the story sums up the last 7 days.
  final bool weekStory;
}
