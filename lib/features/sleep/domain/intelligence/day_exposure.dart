import 'package:herculex/features/sleep/domain/intelligence/intelligence_params.dart';
import 'package:herculex/features/sleep/domain/intelligence/robust_stats.dart';
import 'package:herculex/features/sleep/domain/sleep_tag.dart';

enum ExposureGroup { training, food, body, tag }

/// What happened in the day before a night. [phrase] finishes the sentence
/// "On your nights after …".
enum DayExposure {
  trainingDay('Training day', ExposureGroup.training, 'training'),
  restDay('Rest day', ExposureGroup.training, 'rest days'),
  lateSession(
    'Late session',
    ExposureGroup.training,
    'sessions that ended within 4 h of bed',
  ),
  hardSession('Hard session', ExposureGroup.training, 'hard sessions'),
  heavyLowerBody(
    'Heavy leg day',
    ExposureGroup.training,
    'heavy squat, hinge or lunge work',
  ),
  highVolume('High volume', ExposureGroup.training, 'high-volume sessions'),
  alcohol('Alcohol', ExposureGroup.food, 'alcohol'),
  lateCaffeine('Late caffeine', ExposureGroup.food, 'caffeine late in the day'),
  heavyDinner('Big dinner', ExposureGroup.food, 'big dinners'),
  highCarbDinner('High-carb dinner', ExposureGroup.food, 'high-carb dinners'),
  highFatDinner('High-fat dinner', ExposureGroup.food, 'high-fat dinners'),
  highSodium('Salty day', ExposureGroup.food, 'high-sodium days'),
  lowCalorieDay('Low-calorie day', ExposureGroup.food, 'low-calorie days'),
  fastingOvernight('Fasting overnight', ExposureGroup.food, 'overnight fasts'),
  highSteps('Very active day', ExposureGroup.body, 'very active days'),
  lutealPhase('Luteal phase', ExposureGroup.body, 'luteal-phase nights'),
  lateMeal('Late meal', ExposureGroup.food, 'late meals'),
  stress('Stressful day', ExposureGroup.tag, 'stressful days'),
  screens('Screens in bed', ExposureGroup.tag, 'screens in bed'),
  travel('Travel', ExposureGroup.tag, 'travel days'),
  unwell('Felt off', ExposureGroup.tag, 'days you felt off');

  const DayExposure(this.label, this.group, this.phrase);

  final String label;
  final ExposureGroup group;
  final String phrase;

  /// Whether a person can simply skip this for a few days, which is what a
  /// "try it for 10 nights" trial asks (D47). Training load, body state and
  /// what happened to the person are not offered: nobody should skip legs for
  /// their sleep, or choose to be ill.
  bool get canAvoid => switch (this) {
    lateSession ||
    alcohol ||
    lateCaffeine ||
    heavyDinner ||
    highCarbDinner ||
    highFatDinner ||
    highSodium ||
    lowCalorieDay ||
    fastingOvernight ||
    lateMeal => true,
    _ => false,
  };
}

/// One logged training session of the day.
class SessionSummary {
  const SessionSummary({
    required this.start,
    required this.end,
    this.sessionRpe,
    this.tonnageKg = 0,
    this.hardSets = 0,
    this.lowerBodyCompoundSets = 0,
  });

  final DateTime start;
  final DateTime end;
  final int? sessionRpe;
  final double tonnageKg;

  /// Sets at RPE 8 or above.
  final int hardSets;

  /// Squat, hinge and lunge sets.
  final int lowerBodyCompoundSets;
}

/// What the day's food log says. Dinner is the `dinner` and `snack` slots.
///
/// Late caffeine is caffeine of entries with an eating time at or after
/// `bedtime − caffeineCutoffHoursBeforeBed`, plus caffeine of untimed entries
/// in the dinner and snack slots. [lastMealAt] is the latest eating time
/// shortly before bed, and null when no entry has an eating time: food logged
/// without one is never read as eaten when it was logged (spec §8).
class FoodDaySummary {
  const FoodDaySummary({
    required this.kcal,
    required this.dinnerKcal,
    required this.dinnerCarbsG,
    required this.dinnerFatG,
    required this.sodiumMg,
    required this.alcoholG,
    required this.lateCaffeineMg,
    this.lastMealAt,
  });

  final double kcal;
  final double dinnerKcal;
  final double dinnerCarbsG;
  final double dinnerFatG;
  final double sodiumMg;
  final double alcoholG;
  final double lateCaffeineMg;
  final DateTime? lastMealAt;
}

/// Everything known about the day before the night [nightIso].
class DayInputs {
  const DayInputs({
    required this.nightIso,
    this.bedtime,
    this.sessions = const [],
    this.food,
    this.fastingOvernight = false,
    this.steps,
    this.cyclePhase,
    this.tags = const {},
  });

  final String nightIso;

  /// That night's bedtime, or the usual bedtime when it has not happened yet.
  final DateTime? bedtime;
  final List<SessionSummary> sessions;
  final FoodDaySummary? food;
  final bool fastingOvernight;
  final double? steps;
  final String? cyclePhase;
  final Set<SleepTag> tags;
}

/// The user's own thresholds. A value is null until there are
/// [SleepIntelligenceParams.minNormDays] days with that input.
class PersonalNorms {
  const PersonalNorms({
    this.dinnerKcalP75,
    this.dinnerCarbsP75,
    this.dinnerFatP75,
    this.sodiumP75,
    this.kcalP25,
    this.tonnageP75,
    this.stepsP75,
  });

  final double? dinnerKcalP75;
  final double? dinnerCarbsP75;
  final double? dinnerFatP75;
  final double? sodiumP75;
  final double? kcalP25;
  final double? tonnageP75;
  final double? stepsP75;
}

double? _norm(List<double> values, double p) =>
    values.length < SleepIntelligenceParams.minNormDays
    ? null
    : percentile(values, p);

double _tonnage(DayInputs d) =>
    d.sessions.fold(0.0, (sum, s) => sum + s.tonnageKg);

PersonalNorms personalNorms(List<DayInputs> history) {
  final foods = [
    for (final d in history)
      if (d.food != null) d.food!,
  ];
  List<double> positive(double Function(FoodDaySummary) f) => [
    for (final food in foods)
      if (f(food) > 0) f(food),
  ];
  return PersonalNorms(
    dinnerKcalP75: _norm(positive((f) => f.dinnerKcal), 0.75),
    dinnerCarbsP75: _norm(positive((f) => f.dinnerCarbsG), 0.75),
    dinnerFatP75: _norm(positive((f) => f.dinnerFatG), 0.75),
    sodiumP75: _norm(positive((f) => f.sodiumMg), 0.75),
    kcalP25: _norm(positive((f) => f.kcal), 0.25),
    tonnageP75: _norm([
      for (final d in history)
        if (_tonnage(d) > 0) _tonnage(d),
    ], 0.75),
    stepsP75: _norm([
      for (final d in history)
        if (d.steps != null && d.steps! > 0) d.steps!,
    ], 0.75),
  );
}

bool _atLeast(double value, double? p75, double minimum) =>
    p75 != null && value >= p75 && value >= minimum;

/// The exposures of [day] (spec §4): a session that ended within four hours
/// of bed is late; a hard session is RPE 8 or six hard sets; heavy lower body
/// is six squat, hinge or lunge sets across the day; the dinner, sodium and
/// volume thresholds are the user's own P75 and also an absolute floor.
Set<DayExposure> exposuresFor(DayInputs day, PersonalNorms norms) {
  final out = <DayExposure>{};
  final tags = day.tags;
  final bed = day.bedtime;
  final food = day.food;

  // Training.
  final hasSession = day.sessions.isNotEmpty;
  final lateTag = tags.contains(SleepTag.lateWorkout);
  if (hasSession || lateTag) {
    out.add(DayExposure.trainingDay);
  } else {
    out.add(DayExposure.restDay);
  }
  if (bed != null) {
    final cutoff = bed.subtract(
      const Duration(
        minutes: (SleepIntelligenceParams.lateSessionHours * 60) ~/ 1,
      ),
    );
    if (day.sessions.any((s) => s.end.isAfter(cutoff))) {
      out.add(DayExposure.lateSession);
    }
  }
  if (day.sessions.any(
    (s) =>
        (s.sessionRpe ?? 0) >= SleepIntelligenceParams.hardSessionRpe ||
        s.hardSets >= SleepIntelligenceParams.hardSetsForHardSession,
  )) {
    out.add(DayExposure.hardSession);
  }
  final lowerSets = day.sessions.fold(
    0,
    (sum, s) => sum + s.lowerBodyCompoundSets,
  );
  if (lowerSets >= SleepIntelligenceParams.heavyLowerBodySets) {
    out.add(DayExposure.heavyLowerBody);
  }
  final tonnage = _tonnage(day);
  if (tonnage > 0 && _atLeast(tonnage, norms.tonnageP75, 0)) {
    out.add(DayExposure.highVolume);
  }
  if (lateTag) {
    out
      ..add(DayExposure.lateSession)
      ..add(DayExposure.hardSession);
  }

  // Food.
  if (food != null) {
    if (food.alcoholG >= SleepIntelligenceParams.alcoholGrams) {
      out.add(DayExposure.alcohol);
    }
    if (food.lateCaffeineMg >= SleepIntelligenceParams.lateCaffeineMg) {
      out.add(DayExposure.lateCaffeine);
    }
    final meal = food.lastMealAt;
    if (bed != null && meal != null) {
      final cutoff = bed.subtract(
        Duration(minutes: (SleepIntelligenceParams.lateMealHours * 60).round()),
      );
      if (!meal.isBefore(cutoff)) out.add(DayExposure.lateMeal);
    }
    if (_atLeast(
      food.dinnerKcal,
      norms.dinnerKcalP75,
      SleepIntelligenceParams.heavyDinnerMinKcal,
    )) {
      out.add(DayExposure.heavyDinner);
    }
    if (_atLeast(
      food.dinnerCarbsG,
      norms.dinnerCarbsP75,
      SleepIntelligenceParams.highCarbDinnerMinG,
    )) {
      out.add(DayExposure.highCarbDinner);
    }
    if (_atLeast(
      food.dinnerFatG,
      norms.dinnerFatP75,
      SleepIntelligenceParams.highFatDinnerMinG,
    )) {
      out.add(DayExposure.highFatDinner);
    }
    if (_atLeast(
      food.sodiumMg,
      norms.sodiumP75,
      SleepIntelligenceParams.highSodiumMinMg,
    )) {
      out.add(DayExposure.highSodium);
    }
    final p25 = norms.kcalP25;
    if (food.kcal > 0 && p25 != null && food.kcal <= p25) {
      out.add(DayExposure.lowCalorieDay);
    }
  }
  if (day.fastingOvernight) out.add(DayExposure.fastingOvernight);

  // Body.
  final steps = day.steps;
  if (steps != null && _atLeast(steps, norms.stepsP75, 0)) {
    out.add(DayExposure.highSteps);
  }
  if (day.cyclePhase == 'luteal') out.add(DayExposure.lutealPhase);

  // What the user said.
  if (tags.contains(SleepTag.alcohol)) out.add(DayExposure.alcohol);
  if (tags.contains(SleepTag.lateCaffeine)) out.add(DayExposure.lateCaffeine);
  if (tags.contains(SleepTag.lateMeal)) out.add(DayExposure.lateMeal);
  if (tags.contains(SleepTag.stress)) out.add(DayExposure.stress);
  if (tags.contains(SleepTag.screens)) out.add(DayExposure.screens);
  if (tags.contains(SleepTag.travel)) out.add(DayExposure.travel);
  if (tags.contains(SleepTag.unwell)) out.add(DayExposure.unwell);
  return out;
}
