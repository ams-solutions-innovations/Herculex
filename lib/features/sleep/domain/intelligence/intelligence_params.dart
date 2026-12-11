/// Every number the sleep intelligence engine decides with lives here, so a
/// threshold is never buried in a calculation. "Heuristic" means the value is
/// ours, chosen to be cautious; a named source means the spec (§2) cites it.
library;

/// The metrics a night is compared with the user's own normal on.
/// HRV is measured in ln-ms, everything else in its natural unit.
enum SleepMetric {
  totalSleep,
  awake,
  sleepingHr,
  lowestHr,
  hrv,
  respRate,
  spo2,
  temperature,
}

abstract final class SleepIntelligenceParams {
  // --- Personal baseline -------------------------------------------------

  /// Earlier nights that make up a baseline (heuristic: four weeks).
  static const int baselineNights = 28;

  /// Nights needed before a metric is judged at all (heuristic: two weeks).
  static const int minBaselineNights = 14;

  /// |robust z| at which a metric counts as high or low (heuristic).
  static const double deviationZ = 1.5;

  /// Smallest spread a baseline may have, so a very steady history does not
  /// make every wobble look huge (heuristic; about a device's own resolution).
  static const Map<SleepMetric, double> madFloors = {
    SleepMetric.totalSleep: 15.0, // minutes
    SleepMetric.awake: 5.0, // minutes
    SleepMetric.sleepingHr: 1.0, // bpm
    SleepMetric.lowestHr: 1.0, // bpm
    SleepMetric.hrv: 0.04, // ln-ms
    SleepMetric.respRate: 0.3, // breaths per minute
    SleepMetric.spo2: 0.5, // percentage points
    SleepMetric.temperature: 0.1, // °C
  };

  // --- HRV trend (after Plews et al.) -----------------------------------

  /// Nights in the rolling HRV average (Plews et al.: seven days).
  static const int hrvRollingNights = 7;

  /// Present nights needed inside the rolling window (heuristic).
  static const int hrvMinRollingNights = 5;

  /// Nights before the rolling window that set the normal band (Plews et al.
  /// use about 60 days).
  static const int hrvBaselineNights = 60;

  /// Present nights needed to form the band (heuristic).
  static const int hrvMinBaselineNights = 21;

  /// Band half-width in standard deviations of ln-HRV (heuristic, narrow
  /// like the "smallest worthwhile change" idea in Plews et al.).
  static const double hrvBandSd = 0.5;

  /// Rolling spread below this share of the usual spread is "unusually
  /// steady" (heuristic).
  static const double cvNarrowRatio = 0.75;

  /// Rolling spread above this share of the usual spread is "swinging"
  /// (heuristic).
  static const double cvUnstableRatio = 1.5;

  // --- Overnight strain --------------------------------------------------

  /// Body systems that must move together for "strain" (heuristic).
  static const int strainMinSystems = 2;

  /// Nights looked at for persistence (heuristic).
  static const int persistenceWindow = 3;

  /// Strain nights inside that window that make it persistent (heuristic).
  static const int persistenceMinNights = 2;

  // --- Sleep debt and rhythm --------------------------------------------

  /// Share of debt carried to the next night: about a 4.3-night half-life,
  /// so a week's deficit takes several good nights to clear (Kitamura 2016,
  /// Van Dongen 2003; the exact value is ours).
  static const double debtDecay = 0.85;

  /// Calendar nights the debt recursion runs over (heuristic).
  static const int debtWindowNights = 14;

  /// Calendar days the regularity index covers (Phillips 2017: its own
  /// window choice, ours here).
  static const int sriWindowDays = 14;

  /// Consecutive observed day pairs needed for a regularity index (our
  /// missing-data rule).
  static const int sriMinPairs = 5;

  /// Nights with times needed for bedtime and wake spread (heuristic).
  static const int rhythmMinNights = 5;

  /// Nights the weekend shift looks at (heuristic).
  static const int jetlagWindowNights = 28;

  /// Free (Saturday and Sunday) nights needed for the weekend shift
  /// (heuristic).
  static const int jetlagMinFree = 2;

  /// Other nights needed for the weekend shift (heuristic).
  static const int jetlagMinWork = 3;

  // --- Day exposures -----------------------------------------------------

  /// A session ending less than this long before bed is "late" (2025
  /// wearable cohort: no link at 4 hours or more).
  static const double lateSessionHours = 4.0;

  /// Session RPE at or above which a session is hard (heuristic).
  static const int hardSessionRpe = 8;

  /// Set RPE times ten at or above which a set is hard (heuristic).
  static const int hardSetRpeX10 = 80;

  /// Hard sets that make a session hard (heuristic).
  static const int hardSetsForHardSession = 6;

  /// Squat, hinge or lunge sets that make a heavy leg day (heuristic).
  static const int heavyLowerBodySets = 6;

  /// Alcohol that counts as a drink day: one US standard drink.
  static const double alcoholGrams = 14.0;

  /// Caffeine after the cut-off that counts (heuristic: about half a cup of
  /// coffee).
  static const double lateCaffeineMg = 50.0;

  /// Dinner energy that can count as heavy (heuristic).
  static const double heavyDinnerMinKcal = 700.0;

  /// Dinner carbohydrate that can count as high (heuristic).
  static const double highCarbDinnerMinG = 80.0;

  /// Dinner fat that can count as high (heuristic).
  static const double highFatDinnerMinG = 35.0;

  /// A day's sodium that can count as high (heuristic: well above the 2,300
  /// mg guideline).
  static const double highSodiumMinMg = 3000.0;

  /// Days with an input before "above your usual" thresholds switch on
  /// (heuristic).
  static const int minNormDays = 14;

  // --- Personal patterns -------------------------------------------------

  /// Nights a pattern search looks back over (heuristic).
  static const int patternLookbackNights = 120;

  /// Exposed nights needed (heuristic).
  static const int patternMinWith = 4;

  /// Unexposed nights needed (heuristic).
  static const int patternMinWithout = 8;

  /// Smallest effect, in MADs of all nights, that is tested (heuristic).
  static const double patternMinEffectMads = 0.5;

  /// Shuffles in the permutation test (heuristic).
  static const int patternPermutations = 999;

  /// Seed for those shuffles, so results never change between runs.
  static const int patternSeed = 20261208;

  /// False discovery rate for Benjamini–Hochberg (heuristic).
  static const double patternFdrQ = 0.10;

  /// Share of exposed nights that must sit on the effect's side (heuristic).
  static const double patternMinConsistency = 0.6;

  /// Exposed nights for a pattern to be "consistent" (heuristic).
  static const int patternConsistentWith = 8;

  /// Share on the effect's side for "consistent" (heuristic).
  static const double patternConsistentShare = 0.7;

  /// Nights in a "try it" trial (heuristic).
  static const int trialNights = 10;

  // --- Tonight's outlook -------------------------------------------------

  /// Local hour from which tonight's outlook is shown (heuristic).
  static const int outlookFromHour = 15;

  /// Minutes allowed to fall asleep when suggesting a bedtime (heuristic).
  static const int outlookLatencyMin = 15;

  /// Most debt, in hours, a suggested bedtime tries to repay in one night
  /// (heuristic).
  static const double outlookMaxDebtRepayHours = 1.0;

  /// Hours before bed for the caffeine cut-off (Gardiner 2023: about nine
  /// hours for a regular coffee).
  static const int caffeineCutoffHoursBeforeBed = 9;

  /// A meal this close to bed is "late" (Chung 2020; weak evidence).
  static const double lateMealHours = 3.0;

  /// How far before bed a last meal is looked for (heuristic).
  static const int lateMealLookbackHours = 18;

  // --- Personal score ----------------------------------------------------

  /// Points a night can earn (heuristic; they add up to 100): duration against
  /// the user's need, time awake against their usual, bedtime against their
  /// usual, sleeping heart rate and HRV against their usual, and the stages
  /// against their own. Stages are the smallest part because wrist devices
  /// estimate them poorly (spec §0).
  static const double scoreDurationPoints = 45.0;
  static const double scoreAwakePoints = 15.0;
  static const double scoreBedtimePoints = 15.0;
  static const double scoreVitalsPoints = 15.0;
  static const double scoreStagePoints = 10.0;

  /// Below this share of the need a night is never rated better than "OK",
  /// however steady the rest of it was (heuristic).
  static const double scoreShortNightFraction = 0.75;

  /// A bedtime this close to the usual earns every point; the points fall
  /// linearly to none at [scoreZeroBedtimeMin] (heuristic).
  static const int scoreFullBedtimeMin = 30;
  static const int scoreZeroBedtimeMin = 120;

  /// Robust z, in the bad direction, at which a part of the score is worth
  /// nothing; zero or better in the good direction earns every point
  /// (heuristic).
  static const double scoreZeroZ = 2.0;

  /// Smallest spread, in minutes, a user's own deep or REM history may have
  /// (heuristic; about a device's own resolution).
  static const double stageMadFloorMin = 5.0;
}
